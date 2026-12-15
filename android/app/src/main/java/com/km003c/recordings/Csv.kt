package com.km003c.recordings

import java.io.Writer
import java.math.BigDecimal
import java.math.MathContext
import java.math.RoundingMode.HALF_UP
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs

/** Little-endian records returned by OfflineLog.to_bytes after USB validation. */
class Samples(bytes: ByteArray, val count: Int) {
    private val data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)

    init {
        require(count in 1..65535 && bytes.size == 16 * count) { "Incomplete recording" }
    }


    private val precision = MathContext(6, HALF_UP)

    // Match the original binary-double rounding exactly at half-millivolt/mA ties.
    private fun shown(micro: Long): String {
        if (micro % 1000 == 500L)
            return BigDecimal(micro / 1e6).setScale(3, HALF_UP).stripTrailingZeros().toPlainString()
        val milli = (micro + 500) / 1000
        if (milli % 1000 == 0L) return (milli / 1000).toString()
        return (milli / 1000).toString() + "." + (1000 + milli % 1000).toString().substring(1).trimEnd('0')
    }

    private fun counter(value: Long) =
        (value / 1000000).toString() + "." + (1000000 + value % 1000000).toString().substring(1)

    private fun compact(x: Double) =
        BigDecimal(x, precision).setScale(12, HALF_UP).stripTrailingZeros().toPlainString()

    private fun magnitude(i: Int, col: Int) = abs(data.getInt(16 * i + 4 * col).toLong())
    private fun track(col: Int) = CounterTrack(LongArray(count) { data.getInt(16 * it + 4 * col).toLong() })
    private val energy by lazy { track(3) }
    private val charge by lazy { track(2) }
    val resets by lazy { (energy.events + charge.events).distinct().sorted() }

    val uncertain by lazy { energy.uncertain + charge.uncertain }

    // Read meter integers directly. Keep the original reading even when a counter jumps.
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
        return GraphData(name, rows, true, resets, uncertain).also { it.allBands }
    }

    // Both destinations use the same rounded fields, including the CSV timestamp.
    private fun fields(i: Int, ms: Int): List<String> {
        val voltage = shown(magnitude(i, 0))
        val current = shown(magnitude(i, 1))
        val v = voltage.toDouble()
        val a = current.toDouble()
        return listOf(voltage, current, compact(v * a), if (a == 0.0) "0" else compact(v / a),
            counter(energy.values[i]), counter(charge.values[i]), (i.toLong() * ms).toString())
    }

    fun processedGraph(name: String, ms: Int, check: () -> Unit): GraphData {
        require(ms in 1..255000)
        val rows = List(count) { i ->
            if (i % 256 == 0) check()
            val cells = fields(i, ms)
            Reading(i.toLong() * ms, cells, DoubleArray(6) { cells[it].toDouble() })
        }
        return GraphData(name, rows, false, resets, uncertain).also { it.allBands }
    }

    fun write(out: Writer, ms: Int, progress: (Float) -> Unit = {}) {
        require(ms in 1..255000) { "No valid interval was saved on the meter. Try Raw JSON." }
        out.write("Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\r\n")
        for (i in 0 until count) {
            fields(i, ms).joinTo(out, separator = ",", postfix = "\r\n")
            if ((i + 1) % 256 == 0 || i + 1 == count) progress((i + 1f) / count)
        }
    }
}
