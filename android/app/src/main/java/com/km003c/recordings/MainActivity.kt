package com.km003c.recordings

import android.content.*
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.*
import androidx.compose.ui.unit.*

class MainActivity : ComponentActivity() {
    private val model by viewModels<MeterModel>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme(
                colorScheme =
                    if (isSystemInDarkTheme())
                        darkColorScheme(
                            background = Color(0xff0d1619),
                            surface = Color(0xff182529),
                            onSurface = Color(0xffe6f1ee),
                            primary = Mint,
                            onPrimary = Deep,
                            onSurfaceVariant = Color(0xffadbebd),
                            primaryContainer = Color(0xff17413f),
                        )
                    else
                        lightColorScheme(
                            background = Color(0xfff1f5f4),
                            surface = Color.White,
                            onSurface = Color(0xff13292b),
                            onSurfaceVariant = Color(0xff506466),
                            primary = Color(0xff00695f),
                            onPrimary = Color.White,
                            primaryContainer = Color(0xffd5f4e9),
                        )
            ) {
                val list = rememberLazyListState()
                val graph = model.graph
                val lightUi = !isSystemInDarkTheme() && graph == null
                SideEffect {
                    val bars =
                        androidx.core.view.WindowCompat.getInsetsController(
                            window,
                            window.decorView,
                        )
                    bars.isAppearanceLightStatusBars = lightUi
                    bars.isAppearanceLightNavigationBars = lightUi
                }
                val picker =
                    rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri
                        ->
                        if (uri != null) model.openGraph(uri)
                    }
                val openCsv: () -> Unit = { picker.launch(arrayOf("*/*")) }
                val create =
                    rememberLauncherForActivityResult(
                        ActivityResultContracts.StartActivityForResult()
                    ) { result ->
                        model.finishSave(
                            if (result.resultCode == RESULT_OK) result.data?.data else null
                        )
                    }
                val pending = model.pendingSave
                LaunchedEffect(pending) {
                    if (pending != null && !pending.pickerStarted) {
                        pending.pickerStarted = true
                        try {
                            create.launch(pending.intent())
                        } catch (e: Exception) {
                            model.finishSave(null)
                            model.problem =
                                "Could not open the file picker. Try saving to Downloads."
                        }
                    }
                }
                if (graph != null)
                    key(graph) {
                        var destination by
                            androidx.compose.runtime.saveable.rememberSaveable {
                                mutableStateOf(false)
                            }
                        if (destination)
                            GraphDestination({ destination = false }) { custom ->
                                destination = false
                                model.saveGraph(custom)
                            }
                        GraphViewer(
                            graph,
                            save = if (model.preview != null) ({ destination = true }) else null,
                            saved = if (model.preview != null) model.last?.location else null,
                            saving = model.status != null || pending != null,
                            status = model.status,
                            error = model.problem,
                            openCsv = openCsv,
                            close = model::closeGraph,
                        )
                    }
                else
                    Home(model, list, openCsv) { saved ->
                        try {
                            val send =
                                Intent(Intent.ACTION_SEND).apply {
                                    type = saved.mime
                                    putExtra(Intent.EXTRA_STREAM, saved.uri)
                                    clipData =
                                        ClipData.newUri(contentResolver, saved.name, saved.uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                            startActivity(Intent.createChooser(send, "Share recording"))
                        } catch (e: Exception) {
                            model.problem = "Open the saved file in Files to share your export."
                        }
                    }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        model.sync()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        model.sync()
    }
}

private val Deep = Color(0xff103336)
private val Mint = Color(0xff76efd1)
private val Muted = Color(0xffbcd4d2)

internal fun seconds(ms: Int) =
    ms.toBigDecimal().movePointLeft(3).stripTrailingZeros().toPlainString()

private fun duration(r: Recording): String {
    if (r.ms <= 0) return "Unknown duration"
    val s = (r.count - 1).coerceAtLeast(0).toLong() * r.ms / 1000
    return if (s >= 3600) "${s/3600}h ${s%3600/60}m"
    else if (s >= 60) "${s/60}m ${s%60}s" else "${s}s"
}

@Composable
private fun MeterGraphic() {
    Canvas(Modifier.width(122.dp).height(95.dp)) {
        val k = size.width / 122
        fun pt(x: Int, y: Int) = Offset(x * k, y * k)
        fun rect(x: Int, y: Int, w: Int, h: Int, r: Int, tint: Color) {
            drawRoundRect(tint, pt(x, y), Size(w * k, h * k), CornerRadius(r * k))
        }
        rect(2, 37, 26, 20, 4, Color(0xffb6cac9))
        rect(7, 41, 11, 12, 2, Color(0xff809f9e))
        rect(20, 15, 100, 66, 10, Color(0xff759999))
        rect(21, 16, 98, 64, 10, Color(0xff263f46))
        rect(26, 21, 88, 53, 6, Color(0xff071d22))
        rect(88, 10, 17, 5, 2, Color(0xfff7bd65))
        rect(60, 10, 14, 5, 2, Muted)
        for (y in 31..67 step 9) drawLine(Deep, pt(31, y), pt(109, y), k)
        for (x in 34..109 step 9) drawLine(Deep, pt(x, 27), pt(x, 70), k)
        val path =
            Path().apply {
                moveTo(31 * k, 54 * k)
                listOf(
                        44 to 54,
                        50 to 46,
                        56 to 52,
                        64 to 32,
                        73 to 62,
                        81 to 44,
                        87 to 51,
                        108 to 51,
                    )
                    .forEach { (x, y) -> lineTo(x * k, y * k) }
            }
        drawPath(
            path,
            Mint,
            style = Stroke(2.4f * k, cap = StrokeCap.Round, join = StrokeJoin.Round),
        )
        drawCircle(Color(0xfff7bd65), 2.7f * k, pt(107, 51))
    }
}

@Composable
private fun Home(vm: MeterModel, list: LazyListState, openCsv: () -> Unit, share: (Saved) -> Unit) {
    val colors = MaterialTheme.colorScheme
    val busy = vm.status != null || vm.pendingSave != null
    val view = LocalView.current
    DisposableEffect(busy) {
        view.keepScreenOn = busy
        onDispose { view.keepScreenOn = false }
    }
    var choice by remember(vm.meter, vm.entries) { mutableStateOf<Recording?>(null) }
    var page by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf("") }
    val details = vm.entries
    if (page == "about") {
        About(vm.meter != null, vm.granted, vm.serial) { page = "" }
        return
    }
    if (page == "storage" && details != null) {
        BrowseStorage(details) { page = "" }
        return
    }
    LaunchedEffect(details) { if (details == null && page == "storage") page = "" }
    vm.review?.let { ConfirmRawTotals(it.totals, vm::resolveReview) }
    vm.change?.let { ConfirmChange(it, vm::resolveChange) }
    val ready = vm.granted
    val connected = vm.meter != null
    val rows = vm.entries
    LaunchedEffect(vm.problem, vm.last) {
        if (vm.problem != null || vm.last != null) list.scrollToItem(0)
    }
    vm.transfer?.let { TransferDialog(it) }
    Surface(
        color = colors.background,
        contentColor = colors.onSurface,
        modifier = Modifier.fillMaxSize(),
    ) {
        Box(Modifier.safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
            LazyColumn(
                state = list,
                modifier = Modifier.widthIn(max = 620.dp).fillMaxHeight(),
                contentPadding = PaddingValues(20.dp, 18.dp, 20.dp, 28.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                item {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                "POWER-Z",
                                letterSpacing = 2.sp,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = colors.primary,
                            )
                            Text(
                                "Recordings",
                                style = MaterialTheme.typography.headlineLarge,
                                fontWeight = FontWeight.Bold,
                            )
                        }
                        IconButton(onClick = { page = "about" }, enabled = !busy) {
                            Icon(Icons.Default.Info, "About")
                        }
                        IconButton(onClick = { vm.sync(true) }, enabled = !busy) {
                            Icon(Icons.Default.Refresh, "Refresh")
                        }
                    }
                }
                item {
                    Surface(
                        shape = RoundedCornerShape(24.dp),
                        color = Deep,
                        contentColor = Color.White,
                    ) {
                        Column(Modifier.fillMaxWidth().padding(20.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Box(
                                            Modifier.size(8.dp)
                                                .background(
                                                    if (ready) Mint else Color(0xffffc56b),
                                                    CircleShape,
                                                )
                                        )
                                        Spacer(Modifier.width(8.dp))
                                        Text(
                                            if (ready) "Connected"
                                            else if (connected) "USB detected" else "Disconnected",
                                            color = if (ready) Mint else Color(0xffffd397),
                                            fontSize = 14.sp,
                                        )
                                    }
                                    Text(
                                        "KM003C",
                                        fontSize = 25.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        modifier = Modifier.padding(top = 6.dp),
                                    )
                                    Text(
                                        if (ready)
                                            vm.serial?.let { "Serial $it" } ?: "Serial unavailable"
                                        else "USB-C meter",
                                        color = Muted,
                                        fontSize = 14.sp,
                                    )
                                }
                                MeterGraphic()
                            }
                            if (!ready) {
                                Text(
                                    if (connected)
                                        "Allow USB access to read the recordings saved on your meter."
                                    else
                                        "Connect your phone to the meter’s HID/PC port with a USB-C data cable.",
                                    color = Color.White,
                                    modifier = Modifier.padding(vertical = 14.dp),
                                )
                                Button(
                                    onClick = { vm.sync(true) },
                                    enabled = !busy,
                                    modifier = Modifier.fillMaxWidth(),
                                    colors =
                                        ButtonDefaults.buttonColors(
                                            containerColor = Mint,
                                            contentColor = Deep,
                                        ),
                                ) {
                                    Text(if (connected) "Allow USB access" else "Check connection")
                                }
                            }
                        }
                    }
                }
                if (vm.transfer == null)
                    vm.status?.let { msg ->
                        item {
                            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                                Text(msg, fontWeight = FontWeight.Medium)
                                Spacer(Modifier.height(10.dp))
                                LinearProgressIndicator(Modifier.fillMaxWidth())
                            }
                        }
                    }
                vm.problem?.let { msg ->
                    item {
                        Surface(shape = RoundedCornerShape(18.dp), color = colors.errorContainer) {
                            Column(Modifier.fillMaxWidth().padding(16.dp)) {
                                Text(msg)
                                Row {
                                    TextButton(onClick = { vm.problem = null }) {
                                        Text("Dismiss", color = colors.onErrorContainer)
                                    }
                                    if (ready)
                                        TextButton(onClick = { vm.sync(true) }, enabled = !busy) {
                                            Text("Refresh list", color = colors.onErrorContainer)
                                        }
                                }
                            }
                        }
                    }
                }
                vm.last?.let { saved ->
                    item {
                        Surface(
                            shape = RoundedCornerShape(18.dp),
                            color = colors.primaryContainer,
                            contentColor = colors.onSurface,
                        ) {
                            Column(Modifier.fillMaxWidth().padding(16.dp)) {
                                Text(saved.location, fontWeight = FontWeight.SemiBold)
                                if (!saved.custom) Text(saved.name, fontSize = 14.sp)
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    if (saved.mime == "text/csv")
                                        Button(
                                            onClick = { vm.openGraph(saved.uri, saved.name) },
                                            enabled = !busy,
                                        ) {
                                            Text("View graph")
                                        }
                                    TextButton(onClick = { share(saved) }) {
                                        Icon(Icons.Default.Share, null)
                                        Spacer(Modifier.width(8.dp))
                                        Text("Share file")
                                    }
                                }
                            }
                        }
                    }
                }
                item {
                    Surface(
                        shape = RoundedCornerShape(18.dp),
                        modifier = Modifier.fillMaxWidth(),
                        enabled = !busy,
                        onClick = openCsv,
                    ) {
                        Row(
                            Modifier.padding(16.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            TraceIcon(colors.primary)
                            Column(Modifier.weight(1f).padding(horizontal = 14.dp)) {
                                Text("Open CSV graph", fontWeight = FontWeight.SemiBold)
                                Text(
                                    "Explore a saved recording",
                                    fontSize = 14.sp,
                                    color = colors.onSurfaceVariant,
                                )
                            }
                            Icon(
                                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                null,
                                tint = colors.primary,
                            )
                        }
                    }
                }
                if (ready && rows != null) {
                    item {
                        Row(
                            Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                "On the meter  ·  ${rows.size}",
                                fontWeight = FontWeight.SemiBold,
                                style = MaterialTheme.typography.titleMedium,
                                modifier = Modifier.weight(1f),
                            )
                            TextButton(onClick = { page = "storage" }, enabled = !busy) {
                                Text("Browse storage")
                            }
                        }
                    }
                    if (rows.isEmpty())
                        item {
                            Text(
                                "No saved recordings. Finish a recording on the meter, then tap Refresh."
                            )
                        }
                    items(rows) { r ->
                        RecordingRow(
                            r,
                            !busy,
                            view = { vm.viewRecording(r) },
                            rawView = { vm.viewRawRecording(r) },
                            export = { choice = r },
                        )
                    }
                } else if (!ready)
                    item {
                        Column(
                            Modifier.padding(horizontal = 4.dp, vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Text(
                                "Before connecting",
                                fontWeight = FontWeight.SemiBold,
                                style = MaterialTheme.typography.titleMedium,
                            )
                            Text(
                                "Finish the recording on the meter first. Then view its graph directly or export CSV or raw JSON.",
                                color = colors.onSurfaceVariant,
                            )
                        }
                    }
                item {
                    Text(
                        "Exports go to Downloads / KM003C or a location you choose. Originals stay on the meter.",
                        style = MaterialTheme.typography.bodySmall,
                        color = colors.onSurfaceVariant,
                        modifier = Modifier.padding(4.dp, 10.dp),
                    )
                }
            }
        }
    }
    choice?.let { r ->
        ExportSheet(r, { choice = null }) { raw, custom ->
            choice = null
            vm.export(r, raw, custom)
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ExportSheet(r: Recording, close: () -> Unit, save: (Boolean, Boolean) -> Unit) {
    var mode by remember { mutableIntStateOf(if (r.ms > 0) 0 else 1) }
    ModalBottomSheet(
        onDismissRequest = close,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
    ) {
        Column(
            Modifier.fillMaxWidth()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(22.dp, 0.dp, 22.dp, 26.dp)
        ) {
            Text(
                "Export ${r.name}",
                style = MaterialTheme.typography.headlineSmall,
                fontWeight = FontWeight.Bold,
            )
            Text(
                "${r.count} readings  ·  ${duration(r)}",
                modifier = Modifier.padding(vertical = 8.dp),
            )
            val formats =
                listOf(
                    "Compatible CSV" to
                        if (r.ms > 0) "Use the recorded ${seconds(r.ms)} s interval"
                        else "Unavailable because the meter did not save an interval",
                    "Raw JSON" to "Preserve the meter’s original counters",
                )
            formats.forEachIndexed { i, f ->
                Row(
                    Modifier.fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(
                            if (mode == i) MaterialTheme.colorScheme.primaryContainer
                            else Color.Transparent
                        )
                        .clickable(enabled = i == 1 || r.ms > 0, role = Role.RadioButton) {
                            mode = i
                        }
                        .padding(12.dp, 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RadioButton(mode == i, onClick = null, enabled = i == 1 || r.ms > 0)
                    Column(Modifier.padding(start = 14.dp)) {
                        Text(f.first, fontWeight = FontWeight.SemiBold)
                        Text(f.second, fontSize = 14.sp)
                    }
                }
            }
            Text(
                if (mode == 1) "Raw JSON keeps signed readings and checks the meter’s final totals."
                else "CSV counts Wh and Ah in both directions and skips abrupt counter jumps.",
                modifier = Modifier.padding(vertical = 16.dp),
                style = MaterialTheme.typography.bodyMedium,
            )
            Button(
                onClick = { save(mode == 1, false) },
                enabled = mode == 1 || r.ms > 0,
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            ) {
                Text("Save to Downloads")
            }
            Spacer(Modifier.height(8.dp))
            OutlinedButton(
                onClick = { save(mode == 1, true) },
                enabled = mode == 1 || r.ms > 0,
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            ) {
                Text("Choose location…")
            }
        }
    }
}

@Composable
internal fun RecordingRow(r: Recording, enabled: Boolean, view: () -> Unit, rawView: () -> Unit, export: () -> Unit) {
    val colors = MaterialTheme.colorScheme
    Surface(shape = RoundedCornerShape(18.dp), modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp, 14.dp, 16.dp, 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    r.name,
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f),
                )
                Text(duration(r), fontSize = 14.sp, color = colors.primary)
            }
            Text(
                r.count.toString() +
                    " readings  ·  " +
                    if (r.ms > 0) seconds(r.ms) + " s interval" else "Unknown interval",
                fontSize = 14.sp,
                color = colors.onSurfaceVariant,
            )
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Button(
                    onClick = view,
                    enabled = enabled && r.count > 0 && r.ms > 0,
                    modifier = Modifier.weight(1.25f),
                    contentPadding = PaddingValues(6.dp, 8.dp),
                ) {
                    Text("View graph")
                }
                OutlinedButton(
                    onClick = rawView,
                    enabled = enabled && r.count > 0 && r.ms > 0,
                    modifier = Modifier.weight(1.22f),
                    contentPadding = PaddingValues(3.dp, 8.dp),
                ) {
                    Text("Raw graph")
                }
                OutlinedButton(
                    onClick = export,
                    enabled = enabled && r.count > 0,
                    modifier = Modifier.weight(1f),
                    contentPadding = PaddingValues(6.dp, 8.dp),
                ) {
                    Text("Export")
                }
            }
        }
    }
}

@Composable
internal fun TransferDialog(transfer: MeterTransfer) {
    var now by remember(transfer) { mutableLongStateOf(transfer.started) }
    LaunchedEffect(transfer) {
        while (true) {
            now = System.nanoTime() / 1_000_000
            kotlinx.coroutines.delay(125)
        }
    }
    // Observe the timer in this scope as well as in the dialog so the
    // IO thread's latest snapshot is read before the slots recompose.
    val tick = now
    val current = transfer.state
    val stopping = transfer.cancelled
    val colors = MaterialTheme.colorScheme
    AlertDialog(
        onDismissRequest = {},
        title = { Text(transfer.name, fontWeight = FontWeight.Bold) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        if (stopping) "Cancelling…" else current.phase,
                        Modifier.weight(1f),
                        fontWeight = FontWeight.SemiBold,
                    )
                    if (current.total > 0)
                        Text(
                            (100 * current.done / current.total).toString() + "%",
                            color = colors.primary,
                            fontWeight = FontWeight.Bold,
                        )
                }
                if (current.total > 0) {
                    LinearProgressIndicator(
                        progress = { current.done.toFloat() / current.total },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Text(
                        current.done.toString() +
                            " of " +
                            current.total +
                            " readings  ·  " +
                            (current.total - current.done) +
                            " left"
                    )
                } else LinearProgressIndicator(Modifier.fillMaxWidth())
                val timing = current.timing(tick)
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (current.total > 0)
                        CircularProgressIndicator(Modifier.size(14.dp), strokeWidth = 2.dp)
                    Text(
                        elapsed(tick - transfer.started, false) +
                            " elapsed" +
                            (timing?.let { "  ·  " + it } ?: ""),
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = !stopping && !transfer.committing,
                onClick = { transfer.cancel() },
            ) {
                Text("Cancel")
            }
        },
    )
}

@Composable
internal fun ConfirmRawTotals(totals: MeterTotals, resolve: (Boolean) -> Unit) {
    fun values(c: Counters) = "${c.chargeUah} µAh  ·  ${c.energyUwh} µWh"
    AlertDialog(
        onDismissRequest = { resolve(false) },
        title = { Text("Meter totals differ") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("The last reading differs from the meter’s summary. Raw JSON keeps both sets of values with their original signs.")
                Text("Last reading", style = MaterialTheme.typography.labelLarge)
                Text(values(totals.last))
                Text("Meter summary", style = MaterialTheme.typography.labelLarge)
                Text(values(totals.summary))
            }
        },
        confirmButton = { Button(onClick = { resolve(true) }) { Text("Save raw JSON") } },
        dismissButton = { TextButton(onClick = { resolve(false) }) { Text("Cancel") } },
    )
}
