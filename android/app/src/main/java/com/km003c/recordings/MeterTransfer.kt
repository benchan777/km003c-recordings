package com.km003c.recordings

import java.io.ByteArrayOutputStream
import kotlin.math.ceil

data class Counters(val chargeUah: Int, val energyUwh: Int)

data class MeterTotals(val last: Counters, val summary: Counters)

class MeterGraph(val recording: Recording, val data: GraphData, export: () -> ByteArray) {
    val csv: ByteArray by lazy(export)
}

fun rawPreviewRecording(r: Recording, samples: Samples, check: () -> Unit = {}): MeterGraph {
    require(r.count == samples.count)
    return MeterGraph(r, samples.rawGraph(r.name, r.ms, check)) { compatibleCSV(samples, r.ms) }
}

fun compatibleCSV(samples: Samples, ms: Int, progress: (Float) -> Unit = {}): ByteArray {
    val bytes = ByteArrayOutputStream()
    bytes.bufferedWriter().use { samples.write(it, ms, progress) }
    return bytes.toByteArray()
}

fun previewRecording(r: Recording, csv: ByteArray, resets: List<Int> = emptyList()): MeterGraph =
    MeterGraph(r, csv.inputStream().bufferedReader().use { readGraph(it, r.name, resets) }) { csv }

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
    @Volatile
    var totals: MeterTotals? = null
        private set

    // Called once by the native reader after a successful download.
    fun recordTotals(charge: Int, energy: Int, finalCharge: Int, finalEnergy: Int) {
        totals = MeterTotals(Counters(charge, energy), Counters(finalCharge, finalEnergy))
    }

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

    fun checkActive() {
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
        if (cancelled) return false
        if (total > 0) {
            if (done >= total) update("Checking readings")
            else update("Downloading over USB", done, total)
        }
        return true
    }
}
