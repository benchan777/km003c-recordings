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

    fun write(out: Writer, ms: Int, progress: (Float) -> Unit = {}) {
        require(ms in 1..255000) { "No valid interval was saved on the meter. Try Raw JSON." }
        out.write(
            "Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\r\n"
        )
        for (i in 0 until count) {
            val v = field(i, 0) / 1e6
            val a = field(i, 1) / 1e6
            // The meter can accumulate a little more after the final sample.
            val final = if (i == count - 1) summary else null
            val ah = total(final?.chargeUah ?: data.getInt(i * 16 + 8))
            val wh = total(final?.energyUwh ?: data.getInt(i * 16 + 12))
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
