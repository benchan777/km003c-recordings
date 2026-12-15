package com.km003c.recordings

import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.*
import org.junit.Test

class RecoveryTest {
    private fun samples(values: List<Int>): Samples {
        val b = ByteBuffer.allocate(16 * values.size).order(ByteOrder.LITTLE_ENDIAN)
        for (wh in values) b.putInt(12345678).putInt(-123456).putInt(-100).putInt(-wh)
        return Samples(b.array(), values.size)
    }

    @Test fun compareRawWithCsv() {
        val v = listOf(0, 1000000, 2000000, 0, 100000, 200000, 1000, 10000)
        val s = samples(v)
        val r = Recording("test.d", v.size, 1000, "id")
        val raw = rawPreviewRecording(r, s)
        assertTrue(raw.data.rawMeter)
        assertEquals(listOf(3, 6), raw.data.resets)
        assertEquals("12.345678", raw.data.rows[0].raw[0])
        assertEquals("0.000000", raw.data.rows[3].raw[4])
        val csv = previewRecording(r, raw.csv, s.resets)
        assertEquals(listOf(0.0, 1.0, 2.0, 2.0, 2.1, 2.2, 2.201, 2.21), csv.data.rows.map { it.values[4] })
        assertEquals("0.010000", raw.data.rows.last().raw[4])
        assertEquals("0.000100", csv.data.rows.last().raw[5])
        assertEquals("0.000100", raw.data.rows.last().raw[5])
        assertArrayEquals(compatibleCSV(s, 1000), raw.csv)
        assertEquals(raw.data.resets, csv.data.resets)
    }

    @Test fun rejectDipsAndTemporaryDropouts() {
        for (v in listOf(listOf(-5671, -11247, 456, 700), listOf(100, 90, 110), listOf(100, 0, 101), listOf(100, 0, 1, 102),
            listOf(100, 200, 0), listOf(100, 80, 0, 5), listOf(100, 200, 300))) {
            assertTrue(samples(v).resets.isEmpty())
        }
    }

    @Test fun signedCounterThroughZeroAndDiscontinuity() {
        val c = CounterTrack(longArrayOf(-1847388, -1851643, 1455571, 1456996, 1458387, 1458177, 1457977))
        assertEquals(listOf(2, 5), c.events)
        assertArrayEquals(longArrayOf(1847388, 1851643, 1851643, 1853068, 1854459, 1854669, 1854869), c.values)
        val z = CounterTrack(longArrayOf(6730, 2840, -1372, -5266))
        assertArrayEquals(longArrayOf(6730, 10620, 14832, 18726), z.values)
        assertArrayEquals(longArrayOf(100, 100, 100, 102), CounterTrack(longArrayOf(100, 0, 1, 102)).values)
    }
}
