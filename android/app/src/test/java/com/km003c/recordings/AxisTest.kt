package com.km003c.recordings

import org.junit.Assert.*
import org.junit.Test

class AxisTest {
    @Test fun validateAndResize() {
        for (v in listOf("NaN", "Infinity", "abc", "", "5", "6", "1e25")) {
            val fields = automaticAxes()
            fields[0] = v
            fields[1] = "5"
            assertFalse(fields.limits(Metric.VOLTAGE)!!.valid())
        }
        val fields = automaticAxes()
        fields[0] = "14,666"
        fields[1] = "14.688"
        val range = fields.limits(Metric.VOLTAGE)!!
        assertTrue(range.valid())
        assertEquals(14.666, range.low, 1e-12)
        assertEquals(14.6715, range.resized(.5).low, 1e-12)
        assertEquals(AxisLimits(0.0, 10.0), AxisLimits(0.0, 5.0).resized(2.0))
    }

    @Test fun manualOnlyAffectsSelectedScales() {
        val d = GraphData("test", List(10) { i ->
            Reading(i*1000L, emptyList(), doubleArrayOf(14.66+i*.001, i.toDouble(), 1.0, 1.0, 1.0, 1.0))
        })
        val fields = automaticAxes()
        fields[0]="14.662"
        fields[1]="14.666"
        fields[2]="2"
        fields[3]="6"
        val source = d.bands(d.rows.indices, ALL_TRACES)
        val fixed = d.withLimits(source, d.rows.indices, fields)
        assertEquals(5, fixed.clipped)
        assertFalse(fixed.items[2].fixed)
        assertSame(source, d.withLimits(source, d.rows.indices, automaticAxes()))
        for (n in 3..12) {
            val axis = fixed.items[0].axis(ALL_TRACES, ScaleMode.MANUAL, n)
            assertEquals(14.662, axis.bottom, 0.0)
            assertEquals(14.666, axis.top, 0.0)
            assertEquals(n+1, axis.labels.distinct().size)
            assertEquals("14.666", axis.labels.first())
            assertEquals(1, axis.side(14.66))
            assertEquals(-1, axis.side(14.67))
            val full = fixed.items[0].axis(ALL_TRACES, ScaleMode.FULL, n)
            assertTrue(full.top >= 14.669 && full.bottom <= 14.66)
        }
        val sub = 3..5
        val zoomed = d.withLimits(d.bands(sub,1), sub, fields)
        assertEquals(0,zoomed.clipped)
        assertEquals(14.662,zoomed.items[0].axis(1, ScaleMode.MANUAL,6).bottom,0.0)
    }
}
