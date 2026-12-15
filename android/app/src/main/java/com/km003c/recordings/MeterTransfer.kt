package com.km003c.recordings

import java.io.ByteArrayOutputStream
import kotlin.math.ceil

class MeterGraph(val recording: Recording, val data: GraphData, samples: Samples) {
    val csv: ByteArray by lazy { compatibleCSV(samples, recording.ms) }

    // Build the second series once, on demand, from the same immutable download.
    private val alternate by lazy {
        if (data.rawMeter) samples.processedGraph(recording.name, recording.ms) {}
        else samples.rawGraph(recording.name, recording.ms) {}
    }

    fun series(raw: Boolean) = if (raw == data.rawMeter) data else alternate
}

fun rawPreviewRecording(r: Recording, samples: Samples, check: () -> Unit = {}): MeterGraph {
    require(r.count == samples.count)
    return MeterGraph(r, samples.rawGraph(r.name, r.ms, check), samples)
}

fun compatibleCSV(samples: Samples, ms: Int, progress: (Float) -> Unit = {}): ByteArray {
    val bytes = ByteArrayOutputStream()
    bytes.bufferedWriter().use { samples.write(it, ms, progress) }
    return bytes.toByteArray()
}

fun previewRecording(r: Recording, samples: Samples, check: () -> Unit = {}): MeterGraph {
    require(r.count == samples.count)
    return MeterGraph(r, samples.processedGraph(r.name, r.ms, check), samples)
}

data class TransferSnapshot(
    val phase: String,
    val done: Int,
    val total: Int,
    val start: Long,
    val last: Long,
) {
    fun timing(now: Long): String? {
        if (phase != "Downloading over USB" || done >= total) return null
        val idle = now - last
        if (idle >= 1500)
            return if (done == 0) "Waiting for data · " + idle / 1000 + " s"
            else "Last data " + idle / 1000 + " s ago"
        if (last - start < 2000 || done < total * .03) return null
        val eta = (last - start) / 1000.0 * (total - done) / done
        return if (eta >= 3) "About " + elapsed(ceil(eta).toLong() * 1000) + " left on USB"
        else null
    }
}

// JNI polls this object on the same IO thread as the USB transfer.
// A snapshot is read by the Compose timer even while the device is quiet.
class MeterTransfer(
    val name: String,
    private val clock: () -> Long = { System.nanoTime() / 1_000_000 },
) {
    var title = "Reading recording"
        internal set
    val started = clock()
    @Volatile
    var state = TransferSnapshot("Checking recording", 0, 0, started, started)
        private set

    @Volatile
    var cancelled = false
        private set

    @Volatile
    var committing = false
        private set

    @Synchronized
    fun cancel() {
        if (!committing) cancelled = true
    }

    @Volatile private var disconnected = false

    fun disconnect() { disconnected = true }

    fun checkActive() {
        if (disconnected) throw java.io.IOException("Meter disconnected. Reconnect and select the recording again.")
        if (cancelled) throw java.util.concurrent.CancellationException()
    }

    @Synchronized
    fun commit() {
        checkActive()
        committing = true
        update("Saving file")
    }

    fun update(stage: String, done: Int = 0, total: Int = 0) {
        val prev = state
        if (stage == prev.phase && done == prev.done && total == prev.total) return
        val now = clock()
        val same = stage == prev.phase && total == prev.total && done >= prev.done
        state = TransferSnapshot(stage, done, total, if (same) prev.start else now, now)
    }

    fun report(done: Int, total: Int): Boolean {
        if (cancelled || disconnected) return false
        if (total > 0) {
            if (done >= total) update("Checking readings")
            else update("Downloading over USB", done, total)
        }
        return true
    }
}
