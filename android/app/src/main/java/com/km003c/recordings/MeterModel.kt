package com.km003c.recordings

import android.app.Application
import android.app.PendingIntent
import android.content.*
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import androidx.compose.runtime.*
import androidx.core.content.ContextCompat
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import java.io.IOException
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.*
import org.json.JSONArray

// Native USB errors carry a stable recovery tag. Keep it out of user-facing messages.
internal class RecordingChanged(message: String) : IOException(message)

internal fun shouldRetryUsb(error: IOException, attempt: Int): Boolean {
    val message = error.message ?: throw error
    val detail = message.substringAfter('|')
    return when (message.substringBefore('|')) {
        "KM_STALE" -> throw RecordingChanged(detail)
        "KM_TIMEOUT", "KM_REFUSED" ->
            if (attempt == 0) true else throw IOException(detail, error)
        else -> false
    }
}

object Bridge {
    init {
        System.loadLibrary("kmphone")
    }

    external fun read(fd: Int, key: String, raw: Boolean, blocks: Boolean, transfer: MeterTransfer): ByteArray
}

data class Recording(
    val name: String,
    val count: Int,
    val ms: Int,
    val key: String,
    val limit: Long = 0,
    val reported: Long? = null,
) {
    val bytes: Long
        get() = count * 16L

    fun refreshed(rows: List<Recording>) =
        rows.singleOrNull { it.name == name }?.takeIf { it.count > 0 }

    fun sameTiming(other: Recording) = count == other.count && ms == other.ms
}

// Sort whole records so graph and export requests keep their original USB metadata key.
private val recordingNumber = Regex("""[0-9]+(?=\.[^.]+$|$)""")
internal fun List<Recording>.byRecordingNumber() =
    sortedByDescending { recordingNumber.find(it.name)?.value?.toLongOrNull() }

internal fun catalog(bytes: ByteArray): List<Recording> {
    val rows = JSONArray(bytes.decodeToString())
    return List(rows.length()) { i ->
        val m = rows.getJSONObject(i)
        Recording(
            m.getString("name"),
            m.getInt("count"),
            m.getInt("ms"),
            m.getString("key"),
            m.getLong("limit"),
            m.getLong("reported"),
        )
    }.byRecordingNumber()
}

data class Change(
    val original: Recording,
    val updated: Recording,
    val raw: Boolean,
    val view: Boolean,
    val custom: Boolean,
)

class ExportDocument(val name: String, val mime: String, val bytes: ByteArray) {
    var pickerStarted = false

    fun intent() =
        Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = mime
            putExtra(Intent.EXTRA_TITLE, name)
        }

    fun write(resolver: ContentResolver, uri: Uri) {
        val stream =
            resolver.openOutputStream(uri, "w") ?: error("Unable to write to this location.")
        stream.use { it.write(bytes) }
    }
}

data class Saved(val name: String, val uri: Uri, val mime: String, val custom: Boolean = false) {
    val location
        get() = if (custom) "Saved as $name" else "Saved to Downloads / KM003C"
}

class MeterModel(private val app: Application, private val state: SavedStateHandle) : AndroidViewModel(app) {
    private val cache = PendingExport(app.cacheDir)
    private var pendingId: String?
        get() = state["pendingExport"]
        set(value) { state["pendingExport"] = value }
    private var reading: MeterTransfer? = null
    private val usb = app.getSystemService(UsbManager::class.java)
    private val permission = app.packageName + ".USB_GRANT"
    var meter by mutableStateOf<UsbDevice?>(null)
        private set

    var granted by mutableStateOf(false)
        private set

    var entries by mutableStateOf<List<Recording>?>(null)
        private set

    var status by mutableStateOf<String?>(null)
        private set

    var transfer by mutableStateOf<MeterTransfer?>(null)
        private set

    var problem by mutableStateOf<String?>(null)
    var last by mutableStateOf<Saved?>(null)
    var graph by mutableStateOf<GraphData?>(null)
        private set

    var preview by mutableStateOf<MeterGraph?>(null)
        private set

    var comparison by mutableStateOf<GraphData?>(null)
        private set

    fun selectSeries(raw: Boolean) {
        val source = preview ?: return
        if ((comparison ?: source.data).rawMeter == raw) return
        runTask("Preparing graph…") {
            val series = withContext(Dispatchers.Default) { source.series(raw) }
            if (preview === source) comparison = series
        }
    }

    fun closeGraph() {
        comparison = null
        graph = null
        preview = null
        resumeCatalog()
    }

    var serial by mutableStateOf<String?>(null)
        private set

    var pendingSave by mutableStateOf<ExportDocument?>(null)
        private set

    var change by mutableStateOf<Change?>(null)
        private set

    fun saveGraph(custom: Boolean) {
        val loaded = preview ?: return
        runTask("Saving CSV…") {
            val bytes = withContext(Dispatchers.Default) { loaded.csv }
            save(loaded.recording, false, bytes, custom)
        }
    }

    private fun displayName(uri: Uri) =
        runCatching {
                val column = android.provider.OpenableColumns.DISPLAY_NAME
                app.contentResolver.query(uri, arrayOf(column), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }
            }
            .getOrNull()

    fun finishSave(uri: Uri?) {
        val original = pendingSave
        val id = pendingId
        pendingSave = null
        pendingId = null
        if (uri == null) {
            if (id != null) viewModelScope.launch(Dispatchers.IO) { cache.discard(id) }
            resumeCatalog()
            return
        }
        runTask("Saving file…") {
            last = withContext(Dispatchers.IO) {
                try {
                    val file = original ?: try {
                        cache.recover(checkNotNull(id))
                    } catch (e: Exception) {
                        throw IOException("The temporary export is missing or damaged. Export again.", e)
                    }
                    file.write(app.contentResolver, uri)
                    Saved(displayName(uri) ?: file.name, uri, file.mime, true)
                } finally {
                    if (id != null) cache.discard(id)
                }
            }
        }
    }

    fun openGraph(uri: Uri, filename: String? = null) =
        runTask("Opening CSV…") {
            graph =
                withContext(Dispatchers.IO) {
                    val resolver = app.contentResolver
                    val name = filename ?: displayName(uri) ?: "Recording.csv"
                    val stream =
                        resolver.openInputStream(uri)
                            ?: error("Unable to open this CSV. Select the file again.")
                    stream.bufferedReader().use { readGraph(it, name) }
                }
            preview = null
            comparison = null
        }

    private var awaiting: String? = null
    private var generation = 0
    // USB access can change while the system file picker is in front.
    private var deferredCatalog = false

    private fun resumeCatalog() {
        if (deferredCatalog && pendingId == null && status == null && graph == null) {
            deferredCatalog = false
            if (granted) sync(true)
        }
    }

    private val receiver =
        object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action == permission) {
                    val expected = awaiting ?: return
                    awaiting = null
                    sync()
                    if (meter?.deviceName == expected && !granted)
                        problem = "USB access was declined. Tap Allow USB access to try again."
                } else sync()
            }
        }

    init {
        val active = pendingId
        viewModelScope.launch(Dispatchers.IO) { cache.prune(active) }
        val filter =
            IntentFilter(permission).apply {
                addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
            }
        ContextCompat.registerReceiver(app, receiver, filter, ContextCompat.RECEIVER_NOT_EXPORTED)
    }

    override fun onCleared() {
        reading?.cancel()
        transfer?.cancel()
        app.unregisterReceiver(receiver)
    }

    fun sync(refresh: Boolean = false) {
        try {
            val devices =
                usb.deviceList.values.filter { it.vendorId == 0x5fc9 && it.productId == 0x0063 }
            val next = devices.singleOrNull()
            val allowed = next != null && usb.hasPermission(next)
            val changed = next?.deviceName != meter?.deviceName || allowed != granted
            if (changed) {
                reading?.disconnect()
                generation++
                meter = next
                change = null
                deferredCatalog = false
                serial =
                    if (allowed)
                        runCatching { next.serialNumber?.trim()?.takeIf { it.isNotEmpty() } }
                            .getOrNull()
                    else null
                granted = allowed
                entries = null
                problem = null
                awaiting = null
            }
            if (devices.size > 1) {
                problem = "Connect one KM003C at a time."
                return
            }
            if (!changed && !refresh) return
            if (next == null) {
                if (refresh) problem = "No KM003C found. Check the cable and use the HID/PC port."
            } else if (allowed) {
                if (status == null && pendingId == null && graph == null) load(next)
                else deferredCatalog = true
            } else if (!allowed && refresh) {
                awaiting = next.deviceName
                val pi =
                    PendingIntent.getBroadcast(
                        app,
                        0,
                        Intent(permission).setPackage(app.packageName),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                usb.requestPermission(next, pi)
            }
        } catch (e: Exception) {
            problem = e.message ?: "Unable to access USB."
        }
    }

    private fun runTask(label: String, job: suspend () -> Unit) {
        if (status != null || pendingId != null) return
        status = label
        problem = null
        viewModelScope.launch {
            try {
                job()
            } catch (e: CancellationException) {
                throw e
            } catch (e: LinkageError) {
                problem = "Could not load the ARM64 USB library. " + e.message
            } catch (e: Exception) {
                problem = e.message ?: "Failed to read recording."
            } finally {
                status = null
                transfer = null
                resumeCatalog()
            }
        }
    }

    private suspend fun fetch(
        d: UsbDevice,
        key: String = "",
        raw: Boolean = false,
        monitor: MeterTransfer = MeterTransfer(""),
    ): ByteArray {
        reading = monitor
        try {
            return readConnected(d, key, raw, monitor)
        } finally {
            reading = null
        }
    }

    private suspend fun readConnected(d: UsbDevice, key: String, raw: Boolean, monitor: MeterTransfer): ByteArray {
        val start = generation
        for (attempt in 0..1) {
            try {
                monitor.checkActive()
                check(start == generation) { "Meter disconnected. Reconnect and refresh." }
                val bytes =
                    withContext(Dispatchers.IO) {
                        val connection =
                            usb.openDevice(d)
                                ?: throw IOException(
                                    "Could not open the meter. Reconnect and allow USB access."
                                )
                        try {
                            // Retry from byte zero on a new connection using the original reader.
                            val blocks = key.isNotEmpty() && attempt == 0
                            Bridge.read(connection.fileDescriptor, key, raw, blocks, monitor)
                        } finally {
                            connection.close()
                        }
                    }
                monitor.checkActive()
                check(start == generation) { "USB connection changed. Refresh and retry." }
                return bytes
            } catch (e: IOException) {
                // A native failure can precede the detach broadcast.
                sync()
                monitor.checkActive()
                if (!shouldRetryUsb(e, attempt)) throw e
                status = "Retrying USB transfer…"
                monitor.update("Retrying USB transfer…")
                repeat(10) {
                    delay(100)
                    monitor.checkActive()
                }
                monitor.update("Checking recording")
            }
        }
        error("Transfer failed.")
    }

    private fun load(d: UsbDevice) = runTask("Reading recordings…") { entries = catalog(fetch(d)) }

    fun export(r: Recording, raw: Boolean, custom: Boolean = false) =
        download(r, raw, false, custom)

    fun viewRawRecording(r: Recording) = download(r, true, true, false)

    fun viewRecording(r: Recording) = download(r, false, true, false)

    fun resolveChange(accept: Boolean) {
        val request = change ?: return
        change = null
        if (accept) download(request.updated, request.raw, request.view, request.custom, false)
    }

    private fun download(
        original: Recording,
        raw: Boolean,
        view: Boolean,
        custom: Boolean,
        recover: Boolean = true,
    ) {
        var r = original
        val d = meter ?: return
        if (entries?.contains(r) != true || !granted) {
            problem = "Refresh the recording list and try again."
            return
        }
        if ((!raw || view) && r.ms <= 0) {
            problem = "This recording has no valid interval. Try Raw JSON."
            return
        }
        runTask("Downloading " + r.name + "…") {
            last = null
            val monitor = MeterTransfer(r.name).apply {
                title = when {
                    view && raw -> "Opening raw graph"
                    view -> "Opening graph"
                    raw -> "Exporting raw JSON"
                    else -> "Exporting CSV"
                }
            }
            transfer = monitor
            val bytes =
                try {
                    fetch(d, r.key, raw && !view, monitor)
                } catch (_: RecordingChanged) {
                    check(meter == d && granted) { "Meter disconnected. Reconnect and refresh." }
                    monitor.update("Refreshing recording list")
                    val fresh = catalog(fetch(d, monitor = monitor))
                    entries = fresh
                    val updated = r.refreshed(fresh)
                    check(recover && updated != null) {
                        "Recording list refreshed. Choose a recording again."
                    }
                    if (!r.sameTiming(updated)) {
                        change = Change(r, updated, raw, view, custom)
                        return@runTask
                    }
                    r = updated
                    try {
                        fetch(d, r.key, raw && !view, monitor)
                    } catch (_: RecordingChanged) {
                        entries = catalog(fetch(d, monitor = monitor))
                        error("Recordings are still changing. Finish recording and select again.")
                    }
                }
            monitor.checkActive()
            if (view) {
                monitor.update(if (raw) "Preparing raw graph" else "Preparing graph")
                val model = withContext(Dispatchers.Default) {
                    val samples = Samples(bytes, r.count)
                    if (raw) rawPreviewRecording(r, samples, monitor::checkActive)
                    else previewRecording(r, samples, monitor::checkActive)
                }
                monitor.checkActive()
                preview = model
                graph = model.data
                return@runTask
            }
            val samples = if (raw) null else Samples(bytes, r.count)
            val content =
                if (samples == null) bytes
                else
                    withContext(Dispatchers.Default) {
                        monitor.update("Converting to CSV", 0, r.count)
                        compatibleCSV(samples, r.ms) { fraction ->
                            monitor.checkActive()
                            monitor.update(
                                "Converting to CSV",
                                Math.round(fraction * r.count),
                                r.count,
                            )
                        }
                    }
            monitor.checkActive()
            monitor.commit()
            save(r, raw, content, custom)
        }
    }

    private suspend fun save(r: Recording, raw: Boolean, bytes: ByteArray, custom: Boolean) {
        val base =
            r.name.substringBefore('.').replace(Regex("[^A-Za-z0-9_-]"), "").ifEmpty { "Recording" }
        val stamp =
            LocalDateTime.now()
                .format(DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss", java.util.Locale.US))
        val name = "$base-$stamp" + if (raw) "-raw.json" else "-converted.csv"
        val mime = if (raw) "application/json" else "text/csv"
        if (custom) {
            val document = ExportDocument(name, mime, bytes)
            pendingId = withContext(Dispatchers.IO) { cache.stage(document) }
            pendingSave = document
        } else last = withContext(Dispatchers.IO) { saveToDownloads(name, mime, bytes) }
    }

    private fun saveToDownloads(name: String, mime: String, bytes: ByteArray): Saved {
        val resolver = app.contentResolver
        val values =
            ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(
                    MediaStore.MediaColumns.RELATIVE_PATH,
                    Environment.DIRECTORY_DOWNLOADS + "/KM003C/",
                )
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
        val uri =
            resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: error("Could not create a file in Downloads.")
        try {
            (resolver.openOutputStream(uri) ?: error("Could not open Downloads.")).use {
                it.write(bytes)
            }
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            check(resolver.update(uri, values, null, null) == 1) {
                "Could not publish file to Downloads."
            }
            return Saved(name, uri, mime)
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }.onFailure { e.addSuppressed(it) }
            throw e
        }
    }
}
