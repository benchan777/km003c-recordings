package com.km003c.recordings

import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.random.Random
import org.junit.Assert.*
import org.junit.Test

class ChartTest {
    @Test
    fun scalesUseCorrectExtremes() {
        val random = Random(12)
        for (i in 0..50) {
            val n = if (i == 0) 65535 else random.nextInt(251, 8600)
            val data =
                DoubleArray(n) { j ->
                    when (i % 4) {
                        0 -> random.nextDouble()
                        1 -> random.nextInt(48).toDouble()
                        2 -> -j.toDouble()
                        else -> if (j % 2 == 0) j.toDouble() else n - j.toDouble()
                    }
                }
            val ref = data.sortedArray()
            val limit = n / 50
            data.sortTails(limit)
            for (j in 0..limit) {
                assertEquals(ref[j], data[j], 0.0)
                assertEquals(ref[n - 1 - j], data[n - 1 - j], 0.0)
            }
        }
    }

    @Test
    fun directGraphMatchesExportFields() {
        val b = ByteBuffer.allocate(140 * 16).order(ByteOrder.LITTLE_ENDIAN)
        repeat(140) { i ->
            b.putInt(11901119 + i * 57)
                .putInt(if (i == 0) 0 else (if (i % 3 == 0) -1 else 1) * (1934120 + i * 101))
                .putInt(-123 - i * 80).putInt(-456 - i * 912)
        }
        val r = Recording("A05.d", 140, 5000, "test")
        val loaded = previewRecording(r, Samples(b.array(), 140))
        assertArrayEquals(javaClass.getResourceAsStream("/mac-counters.csv")!!.readBytes(), loaded.csv)
        assertEquals("A05.d", loaded.data.name)
        assertEquals(695000L, loaded.data.rows.last().ms)
        assertEquals("0.127224", loaded.data.rows.last().raw[4])
        assertEquals("0.011243", loaded.data.rows.last().raw[5])
        assertEquals("23.0165", loaded.data.rows[1].raw[2])
        assertEquals("1.934", loaded.data.rows[3].raw[1])
        assertThrows(IllegalArgumentException::class.java) {
            compatibleCSV(Samples(b.array(), 140), 0)
        }
    }

    @Test
    fun timelineAndAllTraces() {
        val d = readGraph(javaClass.getResourceAsStream("/mac.csv")!!.reader(), "test")
        val focus = d.section(.8, .3)
        assertEquals(.5, focus.width / d.full.width, 1e-6)
        assertEquals(.3, focus.start / d.full.width, 1e-6)
        for (mask in 1..ALL_TRACES) {
            for (m in tileOrder) assertTrue(toggleTrace(mask, m) in 1..ALL_TRACES)
            val v = d.visible(focus)
            val bands = d.bands(v, mask)
            assertEquals(Integer.bitCount(mask), bands.items.size)
            for (band in bands.items) for (full in listOf(false, true)) {
                val axis = band.axis(mask, if (full) ScaleMode.FULL else ScaleMode.AUTO, 7)
                assertTrue(axis.step > 0)
                assertEquals(8, axis.labels.distinct().size)
                for (i in v) {
                    val value = d.rows[i].values[band.metric.column]
                    if (full || axis.side(value) == 0) assertTrue(value in axis.bottom..axis.top)
                    assertTrue(axis.y(value) in 0f..1f)
                }
            }
        }
        assertEquals(d.full, d.section(-1.0, 2.0))
        assertEquals(d.minSpan, d.section(.4, .4).width, 1e-6)
    }

    @Test
    fun visiblePeaksAndOffscaleCounts() {
        val rows =
            List(4376) { i ->
                val v = if (i >= 4373) .003 else (14666 + i % 27) / 1000.0
                Reading(i * 1000L, emptyList(), doubleArrayOf(v, v, v, 1.0, i * .004, i * .00028))
            }
        val g = GraphData("test", rows)
        val bands = g.bands(rows.indices, DEFAULT_TRACES)
        assertEquals(3, bands.clipped)
        val v = bands.items.first()
        val a = v.axis(DEFAULT_TRACES, ScaleMode.PRECISION, 8)
        assertEquals(14.664, a.bottom, 1e-6)
        assertEquals(14.696, a.top, 1e-6)
        assertEquals(1, a.side(.003))
        assertEquals(0, v.axis(DEFAULT_TRACES, ScaleMode.FULL, 8).side(.003))
        val keep = mutableListOf<Int>()
        g.traceIndices(rows.indices, g.full, 0, 58f) { keep.add(it) }
        assertEquals(4375, keep.last())
        assertTrue(keep.zipWithNext().all { (x, y) -> x < y })
        fun bin(i: Int) = (g.full.fraction(rows[i].ms) * 58f).toInt()
        for ((_, indices) in rows.indices.groupBy(::bin)) {
            val actual = keep.filter { it in indices }
            assertEquals(
                indices.maxOf { rows[it].values[0] },
                actual.maxOf { rows[it].values[0] },
                0.0,
            )
            assertEquals(
                indices.minOf { rows[it].values[0] },
                actual.minOf { rows[it].values[0] },
                0.0,
            )
        }
    }

    @Test
    fun timingAndCancellation() {
        var now = 0L
        val t = MeterTransfer("A05.d") { now }
        t.report(0, 1126)
        now = 4000
        t.report(400, 1126)
        assertTrue(t.state.timing(now)!!.contains("left on USB"))
        now = 8000
        t.report(996, 1126)
        assertNull(t.state.timing(now))
        now = 14500
        t.report(996, 1126)
        assertEquals("Last data 6 s ago", t.state.timing(now))
        t.report(1028, 1126)
        assertNull(t.state.timing(now))
        t.cancel()
        assertFalse(t.report(1126, 1126))
        assertThrows(java.util.concurrent.CancellationException::class.java) { t.commit() }
        val write = MeterTransfer("file")
        write.commit()
        write.cancel()
        assertFalse(write.cancelled)
    }
}
