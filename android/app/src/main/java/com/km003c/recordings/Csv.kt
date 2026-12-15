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

    // Micro-units are exact. Widen before taking the magnitude of Int.MIN_VALUE.
    private fun total(raw: Int) = BigDecimal.valueOf(abs(raw.toLong()), 6).toPlainString()

    private fun magnitude(i: Int, col: Int) = abs(data.getInt(16 * i + 4 * col).toLong())

    // Work in integer µWh. A real restart stays low on the next sample.
    // Compare unadjusted neighbors, so multiple restarts add each segment once.
    val resets by lazy {
        (1 until count - 1).filter { i ->
            val prior = magnitude(i - 1, 3)
            val now = magnitude(i, 3)
            val next = magnitude(i + 1, 3)
            // A direct direction reversal alone is ambiguous.
            val sameDirection = field(i - 1, 3) * field(i, 3) >= 0
            sameDirection && prior >= 10 && (i == 1 || prior >= magnitude(i - 2, 3)) &&
                now * 100 <= prior * 15 && next >= now && next * 2 <= prior &&
                (i + 2 >= count || magnitude(i + 2, 3) * 5 < prior * 4)
        }
    }

    private fun energy(i: Int, carry: Long): String {
        val raw = magnitude(i, 3)
        val final = if (i == count - 1) summary else null
        if (final == null) return BigDecimal.valueOf(carry + raw, 6).toPlainString()
        if (carry == 0L) return total(final.energyUwh)
        // Prefer the final segment's summary, but never add the carry twice
        // if the meter already reports a whole-recording total.
        val end = abs(final.energyUwh.toLong())
        val value = when {
            end >= raw + carry -> end
            end >= raw && (end - raw) * 2 < carry -> carry + end
            else -> carry + raw
        }
        return BigDecimal.valueOf(value, 6).toPlainString()
    }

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
        var carry = 0L
        var segment = 0
        for (i in 0 until count) {
            if (resets.getOrNull(segment) == i) {
                carry += magnitude(i - 1, 3)
                segment++
            }
            val v = field(i, 0) / 1e6
            val a = field(i, 1) / 1e6
            // The meter can accumulate a little more after the final sample.
            val final = if (i == count - 1) summary else null
            val ah = total(final?.chargeUah ?: data.getInt(i * 16 + 8))
            val wh = energy(i, carry)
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
