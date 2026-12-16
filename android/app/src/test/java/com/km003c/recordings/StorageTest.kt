package com.km003c.recordings

import org.junit.Assert.*
import org.junit.Test

class StorageTest {
    val first = Recording("A01.d", 4376, 1000, "original", 10000, 4376)
    val second = first.copy(name = "A02.d", key = "b")

    @Test
    fun numericOrderPreservesMeterKeys() {
        val ten = first.copy(name = "A10.d", key = "ten")
        val nine = second.copy(name = "A9.d", key = "nine")
        val other = first.copy(name = "Unknown.d", key = "unknown")
        val sorted = listOf(other, nine, first, ten, second).byRecordingNumber()
        assertEquals(listOf("ten", "nine", "b", "original", "unknown"), sorted.map { it.key })
        assertSame(ten, sorted.first())
    }

    @Test
    fun intervalLabels() {
        assertEquals("1 s interval", first.intervalText())
        assertEquals("0.125 s interval", first.copy(ms = 125).intervalText())
        assertEquals("Unknown interval", first.copy(ms = 0).intervalText())
    }

    @Test
    fun storageBytes() {
        assertEquals(70016L, first.bytes)
        assertEquals(1048560L, first.copy(count = 65535).bytes)
    }

    @Test
    fun storageUnits() {
        fun size(bytes: Long) = storageSize(bytes, java.util.Locale.US)
        assertEquals("0 bytes", size(0))
        assertEquals("96 bytes", size(96))
        assertEquals("999 bytes", size(999))
        assertEquals("1 KB", size(1000))
        assertEquals("70.02 KB", size(first.bytes))
        assertEquals("140.03 KB", size(first.bytes + second.bytes))
        assertEquals("999.98 KB", size(999984))
        assertEquals("1 MB", size(1000000))
        assertEquals("1.05 MB", size(65535L * 16))
        assertEquals("70,02 KB", storageSize(first.bytes, java.util.Locale.GERMANY))
    }

    @Test
    fun recovery() {
        val newKey = first.copy(key = "new")
        assertEquals(newKey, first.refreshed(listOf(second, newKey)))
        assertTrue(first.sameTiming(newKey))
        assertFalse(first.sameTiming(newKey.copy(count = 4377)))
        assertFalse(first.sameTiming(newKey.copy(ms = 10000)))
    }

    @Test
    fun rejectAmbiguousMissingOrEmpty() {
        assertNull(first.refreshed(listOf(second)))
        assertNull(first.refreshed(listOf(first, first.copy(key = "other"))))
        assertNull(first.refreshed(listOf(first.copy(count = 0))))
    }
}
