package com.km003c.recordings

import org.junit.Assert.*
import org.junit.Test

class HistoryTest {
    @Test
    fun allVersionsNewestFirst() {
        assertEquals(BuildConfig.VERSION_NAME, androidReleases.first().version)
        assertEquals((BuildConfig.VERSION_CODE downTo 1).toList(), androidReleases.map { it.build })
        assertEquals(androidReleases.size, androidReleases.distinctBy { it.version }.size)
        assertTrue(androidReleases.all { it.title.isNotBlank() && it.summary.isNotBlank() })
        assertEquals("1.0.0", androidReleases.last().version)
    }
}
