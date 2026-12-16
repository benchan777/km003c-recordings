package com.km003c.recordings

import org.junit.Assert.*
import org.junit.Test

class AdaptiveTest {
    private fun fixture() = GraphData("Gap", List(100) { i ->
        Reading(1000L * i + if (i >= 50) 5000 else 0, emptyList(),
            doubleArrayOf(if (i%2 == 0) 11.99 else 12.01, 1.7, if (i == 50) 80.0 else 20.0,
                2.0, i*.1, i*.01))
    })

    @Test fun floorsAndPeaks() {
        val d = fixture()
        val nav = ScaleMode.NAVIGATOR
        val expected = listOf(.5, .34, 4.12)
        for (band in d.allBands.items.take(3)) {
            val axis = band.axis(ALL_TRACES, nav, 8)
            assertEquals(expected[band.metric.column], band.metric.minimumSpan(band.mean, nav), 1e-10)
            assertTrue(axis.top >= band.high && axis.bottom <= band.low)
            assertEquals(0.0, band.axis(1, ScaleMode.ZERO, 8).bottom, 0.0)
        }
        val quiet = d.bands(0..49, DEFAULT_TRACES).items
        for ((index, span) in listOf(.05, .085, 1.0).withIndex()) {
            val a = quiet[index].axis(DEFAULT_TRACES, ScaleMode.AUTO, 7)
            assertTrue(a.top - a.bottom >= span - 1e-9)
            assertTrue(a.labels.none { it.endsWith(".0") || it == "-0" })
        }
        assertTrue(quiet[2].axis(DEFAULT_TRACES, ScaleMode.AUTO, 8).top < 80)
        assertEquals(2.0, Metric.POWER.minimumSpan(5.0, nav), 0.0)
        assertEquals(20.0, Metric.POWER.minimumSpan(100.0, nav), 0.0)
        assertEquals(.2, Metric.CURRENT.minimumSpan(.5, nav), 0.0)
        assertEquals(1.0, Metric.CURRENT.minimumSpan(5.0, nav), 0.0)
        val low = Band(Metric.POWER,.1,.1,GraphScale(.1,.1,0,0),mean=.1).axis(4,nav,8)
        assertTrue(low.bottom == 0.0 && low.top >= 2)
    }

    @Test fun gapsAndExactTotals() {
        val d = fixture()
        assertTrue(d.gapBefore(50))
        val ids = mutableListOf<Int>()
        d.traceIndices(48..52, d.full, 2, .1f) { ids.add(it) }
        assertTrue(49 in ids && 50 in ids)
        assertEquals(20.0,d.displayValue(49,2,true),0.0)
        assertEquals(40.0,d.displayValue(50,2,true),0.0)
        assertEquals(35.0,d.displayValue(51,2,true),0.0)
        assertEquals(80.0,d.displayValue(50,2,false),0.0)
        for (i in d.rows.indices) for (col in 4..5)
            assertEquals(d.rows[i].values[col],d.displayValue(i,col,true),0.0)
        val axis = d.bands(0..49,4).items.single().axis(4,ScaleMode.AUTO,8)
        assertEquals(0,axis.side(20.0))
        assertEquals(0f,axis.y(80.0,20.0),0f)
        assertTrue(axis.y(20.0,20.1) in .01f.. .99f)
    }
}
