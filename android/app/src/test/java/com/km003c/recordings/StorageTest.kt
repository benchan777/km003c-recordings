package com.km003c.recordings

import org.junit.Assert.*
import org.junit.Test

class StorageTest {
    val first = Recording("A01.d", 4376, 1000, "original", 10000, 4376)
    val second = first.copy(name = "A02.d", key = "b")

    @Test
    fun storageBytes() {
        assertEquals(70016L, first.bytes)
        assertEquals(1048560L, first.copy(count = 65535).bytes)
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
