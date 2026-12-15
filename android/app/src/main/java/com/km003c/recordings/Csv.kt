package com.km003c.recordings

import java.io.Writer
import java.math.BigDecimal
import java.math.MathContext
import java.math.RoundingMode.HALF_UP
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs

/** Little-endian records returned by OfflineLog.to_bytes after USB validation. */
class Samples(bytes: ByteArray, val count: Int, private val summary: Counters? = null) {
    private val data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)

    init {
        require(count in 1..65535 && bytes.size == 16 * count) { "Incomplete recording" }
    }

    private fun field(i: Int, column: Int) = data.getInt(i * 16 + column * 4).toDouble()

    private val precision = MathContext(6, HALF_UP)

    private fun shown(x: Double) = BigDecimal(x).setScale(3, HALF_UP).stripTrailingZeros()

    private fun compact(x: Double) =
        BigDecimal(x, precision).setScale(12, HALF_UP).stripTrailingZeros().toPlainString()

    private fun magnitude(i: Int, col: Int) = abs(data.getInt(16 * i + 4 * col).toLong())
    private fun track(col: Int) = CounterTrack(LongArray(count) { data.getInt(16 * it + 4 * col).toLong() })
    private val energy by lazy { track(3) }
    private val charge by lazy { track(2) }
    val resets by lazy { (energy.events + charge.events).distinct().sorted() }

    // Read meter integers directly. The summary belongs only to CSV export.
    fun rawGraph(name: String, ms: Int, check: () -> Unit): GraphData {
        require(ms in 1..255000)
        val rows = List(count) { i ->
            if (i % 256 == 0) check()
            val v = magnitude(i, 0)
            val a = magnitude(i, 1)
            val power = BigDecimal.valueOf(v * a, 12).stripTrailingZeros()
            val resistance = if (a == 0L) BigDecimal.ZERO else
                BigDecimal.valueOf(v).divide(BigDecimal.valueOf(a), 6, HALF_UP).stripTrailingZeros()
            val fields = listOf(
                BigDecimal.valueOf(v, 6), BigDecimal.valueOf(a, 6), power, resistance,
                BigDecimal.valueOf(magnitude(i, 3), 6), BigDecimal.valueOf(magnitude(i, 2), 6),
            )
            Reading(i.toLong() * ms, fields.map { it.toPlainString() }, DoubleArray(6) { fields[it].toDouble() })
        }
        return GraphData(name, rows, true, resets).also { it.allBands }
    }

    fun write(out: Writer, ms: Int, progress: (Float) -> Unit = {}) {
        require(ms in 1..255000) { "No valid interval was saved on the meter. Try Raw JSON." }
        out.write(
            "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\r\n"
        )
        val finalWh = energy.finalValue(summary?.energyUwh)
        val finalAh = charge.finalValue(summary?.chargeUah)
        for (i in 0 until count) {
            val v = field(i, 0) / 1e6
            val a = field(i, 1) / 1e6
            val ah = BigDecimal.valueOf(if (i == count - 1) finalAh else charge.values[i], 6).toPlainString()
            val wh = BigDecimal.valueOf(if (i == count - 1) finalWh else energy.values[i], 6).toPlainString()
            val vd = shown(abs(v))
            val ad = shown(abs(a))
            val power = compact(vd.toDouble() * ad.toDouble())
            val resistance = if (ad.signum() == 0) "0" else compact(vd.toDouble() / ad.toDouble())
            out.write(
                "${vd.toPlainString()},${ad.toPlainString()},$power,$resistance,$wh,$ah,${i.toLong()*ms}\r\n"
            )
            if ((i + 1) % 256 == 0 || i + 1 == count) progress((i + 1f) / count)
        }
    }
}
