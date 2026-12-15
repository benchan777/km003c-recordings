package com.km003c.recordings

import java.io.Writer
import java.math.BigDecimal
import java.math.MathContext
import java.math.RoundingMode.HALF_UP
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.*

/** Little-endian records returned by OfflineLog.to_bytes after USB validation. */
class Samples(bytes: ByteArray, val count: Int) {
    private val data = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
    init { require(count in 1..65535 && bytes.size == 16 * count) { "Incomplete recording" } }
    private fun field(i: Int, column: Int) = data.getInt(i * 16 + column * 4).toDouble()

    fun suggestedMs(): Int? {
        val candidates = mutableListOf<Double>()
        for (i in 1 until count) {
            val v = field(i,0)
            val a = field(i,1)
            if (abs(a)<100000 || v<1000000 || abs(a-field(i-1,1))>abs(a)*.08 ||
                abs(v-field(i-1,0))>v*.08) continue
            val q = (field(i,2)-field(i-1,2))*3600000/a
            val e = (field(i,3)-field(i-1,3))*3600000/(v*a/1000000)
            if (q in 700.0..145000.0 && e in 700.0..145000.0 && abs(q-e)<=.18*max(q,e)) candidates.add(q)
        }
        if (candidates.size<16) return null
        candidates.sort()
        val median = candidates[candidates.size/2]
        val ms = (median / 1000).roundToInt()*1000
        if (ms !in 1000..120000 || abs(ms-median)>ms*.18) return null
        return ms.takeIf { candidates.count { abs(it-ms)<=ms*.2 } >= max(16,ceil(candidates.size*.75).toInt()) }
    }

    private val precision = MathContext(6, HALF_UP)
    private fun shown(x: Double) = BigDecimal(x).setScale(3,HALF_UP).stripTrailingZeros()
    private fun compact(x: Double) = BigDecimal(x,precision).setScale(12,HALF_UP).stripTrailingZeros().toPlainString()
    private fun total(x: Double) = BigDecimal(x).setScale(6,HALF_UP).toPlainString()

    fun write(out: Writer, ms: Int, progress: (Float)->Unit = {}) {
        require(ms in 1..255000) { "Invalid recorded interval. Choose a custom interval." }
        out.write("Voltage(V),Current(A),Power(W),Resistance(R),Energy(Wh),Capacity(Ah),Time(ms)\r\n")
        var wh = 0.0
        var ah = 0.0
        for (i in 0 until count) {
            val v = field(i,0)/1e6
            val a = field(i,1)/1e6
            if (i>0) {
                wh += v*a*ms/3600000
                ah += a*ms/3600000
            }
            val vd = shown(v)
            val ad = shown(a)
            val power = compact(vd.toDouble()*ad.toDouble())
            val resistance = if (ad.signum()==0) "0" else compact(vd.toDouble()/ad.toDouble())
            out.write("${vd.toPlainString()},${ad.toPlainString()},$power,$resistance,${total(wh)},${total(ah)},${i.toLong()*ms}\r\n")
            if ((i+1)%256==0 || i+1==count) progress((i+1f)/count)
        }
    }
}
