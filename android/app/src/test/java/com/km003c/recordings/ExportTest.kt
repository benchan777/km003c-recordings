package com.km003c.recordings
import org.junit.Test
import org.junit.Assert.*
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.io.StringWriter

class ExportTest {
    @Test fun compareMac() {
        val b=ByteBuffer.allocate(16*140).order(ByteOrder.LITTLE_ENDIAN)
        repeat(140) { i ->
            b.putInt(11901119+i*57).putInt(if (i==0) 0 else (if(i%3==0) -1 else 1)*(1934120+i*101)).putLong(0L)
        }
        val output=StringWriter()
        Samples(b.array(),140).write(output,5000)
        assertEquals(javaClass.getResourceAsStream("/mac.csv")!!.reader().readText(),output.toString())
    }
    @Test fun cadence() {
        val b=ByteBuffer.allocate(16*7681).order(ByteOrder.LITTLE_ENDIAN)
        repeat(7681) {i->b.putInt(10000000).putInt(1000000).putInt((i*1e6/3600).toInt()).putInt((i*1e7/3600).toInt())}
        val s=Samples(b.array(),7681)
        val output=StringWriter()
        s.write(output,1000)
        assertTrue(output.toString().endsWith("21.333333,2.133333,7680000\r\n"))
    }
    @Test(expected=IllegalArgumentException::class) fun truncated() { Samples(ByteArray(15),1) }
    @Test fun noInterval() {
        assertThrows(IllegalArgumentException::class.java){Samples(ByteArray(32),2).write(StringWriter(),0)}
    }
    @Test fun recordedStep() {
        val out=StringWriter()
        Samples(ByteArray(48),3).write(out,10000)
        assertTrue(out.toString().endsWith(",20000\r\n"))
    }
    @Test fun largeTime() {
        val out=StringWriter()
        Samples(ByteArray(16*18001),18001).write(out,120000)
        assertTrue(out.toString().endsWith(",2160000000\r\n"))
    }
}
