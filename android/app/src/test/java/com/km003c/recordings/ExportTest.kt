package com.km003c.recordings

import java.io.IOException
import java.io.StringWriter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.*
import org.junit.Test

class ExportTest {
    @Test
    fun recoveryUsesOnlyNativeTagsAndRetriesOnce() {
        for (tag in listOf("KM_TIMEOUT", "KM_REFUSED")) {
            val error = IOException("$tag|USB failure")
            assertTrue(shouldRetryUsb(error, 0))
            val last = assertThrows(IOException::class.java) { shouldRetryUsb(error, 1) }
            assertEquals("USB failure", last.message)
        }
        assertThrows(RecordingChanged::class.java) {
            shouldRetryUsb(IOException("KM_STALE|Recording changed"), 0)
        }
        assertFalse(shouldRetryUsb(IOException("Invalid packet"), 0))
        assertFalse(shouldRetryUsb(IOException("timeout in filename"), 0))
    }

    @Test
    fun compareMac() {
        val b = ByteBuffer.allocate(16 * 140).order(ByteOrder.LITTLE_ENDIAN)
        repeat(140) { i ->
            b.putInt(11901119 + i * 57)
                .putInt(if (i == 0) 0 else (if (i % 3 == 0) -1 else 1) * (1934120 + i * 101))
                .putInt(-123 - i * 80).putInt(-456 - i * 912)
        }
        val output = StringWriter()
        Samples(b.array(), 140).write(output, 5000)
        assertEquals(
            javaClass.getResourceAsStream("/mac-counters.csv")!!.reader().readText(),
            output.toString(),
        )
    }

    @Test
    fun constantSampleCountersRemainUnchanged() {
        val data = ByteBuffer.allocate(16 * 4).order(ByteOrder.LITTLE_ENDIAN)
        for (a in listOf(0, -2000000, 1000000, 1000000)) data
            .putInt(9000000)
            .putInt(a)
            .putInt(-123)
            .putInt(-456)
        val original = data.array().clone()
        val csv = compatibleCSV(Samples(data.array(), 4), 1000).decodeToString().trim().lines()
        assertEquals("9,0,0,0,0.000456,0.000123,0", csv[1])
        assertEquals("9,2,18,4.5,0.000456,0.000123,1000", csv[2])
        assertEquals("9,1,9,9,0.000456,0.000123,2000", csv[3])
        assertEquals("9,1,9,9,0.000456,0.000123,3000", csv[4])
        assertArrayEquals(original, data.array())
    }

    @Test
    fun singleSampleKeepsBothSignedMagnitudesWithoutOverflow() {
        val data = ByteBuffer.allocate(16).order(ByteOrder.LITTLE_ENDIAN)
            .putInt(9000000).putInt(1000000).putInt(Int.MIN_VALUE).putInt(-20405210)
        val csv = compatibleCSV(Samples(data.array(), 1), 1000)
        assertTrue(csv.decodeToString().endsWith(",20.405210,2147.483648,0\r\n"))
    }

    @Test
    fun everyNormalSampleMatchesTheStoredCounters() {
        val b = ByteBuffer.allocate(16 * 3).order(ByteOrder.LITTLE_ENDIAN)
        for (i in 1..3) b.putInt(5000000).putInt(-2000000).putInt(-i * 11).putInt(-i * 125)
        val r = Recording("test.d", 3, 1000, "id")
        val raw = rawPreviewRecording(r, Samples(b.array(), 3))
        val preview = previewRecording(r, Samples(b.array(), 3))
        for (i in 0..2) {
            assertEquals(raw.data.rows[i].raw.slice(4..5), preview.data.rows[i].raw.slice(4..5))
        }
        assertEquals(listOf("0.000375", "0.000033"), preview.data.rows.last().raw.slice(4..5))
    }

    @Test
    fun cadence() {
        val b = ByteBuffer.allocate(16 * 7681).order(ByteOrder.LITTLE_ENDIAN)
        repeat(7681) { i ->
            b.putInt(10000000)
                .putInt(1000000)
                .putInt((i * 1e6 / 3600).toInt())
                .putInt((i * 1e7 / 3600).toInt())
        }
        val s = Samples(b.array(), 7681)
        val output = StringWriter()
        s.write(output, 1000)
        assertTrue(output.toString().endsWith("21.333333,2.133333,7680000\r\n"))
    }

    @Test(expected = IllegalArgumentException::class)
    fun truncated() {
        Samples(ByteArray(15), 1)
    }

    @Test
    fun noInterval() {
        assertThrows(IllegalArgumentException::class.java) {
            Samples(ByteArray(32), 2).write(StringWriter(), 0)
        }
    }

    @Test
    fun recordedStep() {
        val out = StringWriter()
        Samples(ByteArray(48), 3).write(out, 10000)
        assertTrue(out.toString().endsWith(",20000\r\n"))
    }

    @Test
    fun largeTime() {
        val out = StringWriter()
        Samples(ByteArray(16 * 18001), 18001).write(out, 120000)
        assertTrue(out.toString().endsWith(",2160000000\r\n"))
    }
}
