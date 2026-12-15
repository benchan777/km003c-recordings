package com.km003c.recordings

import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.io.IOException
import org.junit.Assert.*
import org.junit.Test
import org.junit.Rule
import org.junit.rules.TemporaryFolder

class MaintenanceTest {
    @get:Rule val folder = TemporaryFolder()

    @Test fun prolongedDropoutVersusRealRestart() {
        for (sign in listOf(-1L, 1L)) {
            val track = CounterTrack(longArrayOf(sign*1000, 0, 0, 0, sign*1010, sign*1020))
            assertArrayEquals(longArrayOf(1000,1000,1000,1000,1010,1020), track.values)
            assertEquals(setOf(1), track.uncertain)
            assertEquals(listOf(1), track.events)
        }
        assertArrayEquals(longArrayOf(1000,1000,1000,1000,1010,1020),
            CounterTrack(longArrayOf(1000,0,0,0,10,20)).values)
    }

    @Test fun zoomBufferPreservesOutliersAndAxisBounds() {
        val rows = List(3000) { i ->
            Reading(i.toLong(), emptyList(), DoubleArray(6) { col ->
                if (i == 300 + col) 999.0 else ((i + col) % 15).toDouble()
            })
        }
        val graph = GraphData("test", rows)
        val window = 150..2400
        val result = graph.bands(window, ALL_TRACES)
        assertEquals(6, result.clipped)
        for (band in result.items) {
            val original = window.map { rows[it].values[band.metric.column] }.toDoubleArray()
            assertEquals(original.min(), band.low, 0.0)
            assertEquals(original.max(), band.high, 0.0)
            assertEquals(graphScale(original), band.focus)
        }
    }

    @Test fun freshCacheInstanceRecoversOnlyIntactFiles() {
        val dir = folder.newFolder()
        val cache = PendingExport(dir)
        val doc = ExportDocument("sample.json", "application/json", byteArrayOf(1,2,3))
        val id = cache.stage(doc)
        val restored = PendingExport(dir).recover(id)
        assertArrayEquals(doc.bytes, restored.bytes)
        assertEquals(doc.name, restored.name)
        assertEquals(doc.mime, restored.mime)
        val target = dir.walk().single { it.isFile }
        val bytes = target.readBytes()
        bytes[bytes.lastIndex] = 0
        target.writeBytes(bytes)
        assertThrows(IllegalArgumentException::class.java) { cache.recover(id) }
        cache.discard(id)
        assertFalse(target.exists())
        assertThrows(IOException::class.java) { cache.recover(id) }
    }

    @Test fun detachedTransfersCannotCommitOrReportProgress() {
        val first = MeterTransfer("A")
        assertTrue(first.report(1,10))
        first.disconnect()
        assertFalse(first.report(2,10))
        assertThrows(IOException::class.java) { first.commit() }
        assertTrue(MeterTransfer("A").report(1,10))
    }

    @Test fun previewMatchesEveryExportFieldAtRoundingBoundaries() {
        val input = listOf(0,1,499,500,501,-1500,12500,999500,Int.MAX_VALUE,Int.MIN_VALUE)
        val b = ByteBuffer.allocate(16*input.size).order(ByteOrder.LITTLE_ENDIAN)
        input.forEachIndexed { i,v -> b.putInt(v).putInt(input[input.lastIndex-i]).putInt(i).putInt(i*5) }
        val samples = Samples(b.array(), input.size)
        val graph = previewRecording(Recording("A",input.size,1000,"key"),samples)
        val imported = readGraph(graph.csv.inputStream().reader(), "A")
        input.forEachIndexed { i,v ->
            val expected = java.math.BigDecimal(kotlin.math.abs(v.toDouble())/1e6)
                .setScale(3,java.math.RoundingMode.HALF_UP).stripTrailingZeros().toPlainString()
            assertEquals(expected, graph.data.rows[i].raw[0])
            assertEquals(imported.rows[i].raw, graph.data.rows[i].raw)
            assertArrayEquals(imported.rows[i].values, graph.data.rows[i].values,0.0)
        }
        assertThrows(IllegalArgumentException::class.java) { Samples(b.array().dropLast(1).toByteArray(),input.size) }
    }
}
