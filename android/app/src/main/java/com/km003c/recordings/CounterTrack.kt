package com.km003c.recordings

import kotlin.math.abs

// Keep the meter's signed micro-units until after subtraction. The magnitude
// of a signed total can fall for minutes while current flows in reverse.
internal class CounterTrack(raw: LongArray) {
    val values = LongArray(raw.size)
    val events = mutableListOf<Int>()
    val uncertain = mutableSetOf<Int>()
    init {
        values[0] = abs(raw[0])
        var i = 1
        while (i < raw.size) {
            val before = raw[i - 1]
            val current = raw[i]
            val prior = abs(before)
            val now = abs(current)
            val step = abs(current - before)
            val left = if (i > 1) abs(before - raw[i - 2]) else 0L
            val right = if (i < raw.lastIndex) abs(raw[i + 1] - current) else 0L
            val changedSign = before * current < 0
            val descending = now < prior
            val approachingZero = i > 1 && prior < abs(raw[i - 2])
            val nearZero = !changedSign && prior >= 10 && !approachingZero && now * 100 <= prior * 15

            // A transient zero followed immediately by the original level
            // is a missing reading. Bridge it once, without counting a round trip.
            if (nearZero) {
                // Repeated missing samples used to add the entire counter again.
                // Bridge a flat zero run only when the old level returns within
                // a small tolerance. A low restart keeps its own increments.
                if (current == 0L) {
                    var end = i + 1
                    while (end < raw.size && raw[end] == 0L) end++
                    if (end - i >= 3 && end < raw.size && before * raw[end] > 0 &&
                        abs(raw[end] - before) <= prior / 20) {
                        values.fill(values[i - 1], i, end)
                        values[end] = values[i - 1] + abs(raw[end] - before)
                        events.add(i)
                        uncertain.add(i)
                        i = end + 1
                        continue
                    }
                }
                val rebound = (i + 1..minOf(i + 2, raw.lastIndex)).firstOrNull {
                    before * raw[it] > 0 && abs(raw[it]) * 5 >= prior * 4
                }
                if (rebound != null) {
                    for (j in i until rebound) values[j] = values[i - 1]
                    values[rebound] = values[i - 1] + abs(raw[rebound] - before)
                    i = rebound + 1
                    continue
                }
            }
            val reset = nearZero && i < raw.lastIndex && abs(raw[i + 1]) in now..(prior / 2)
            // The instantaneous change must dwarf BOTH neighboring increments.
            // Skip only that unknown interval, then use the new signed baseline.
            val jump = (changedSign || descending) && step > 8 * maxOf(10L, left, right)
            val increment = when {
                reset -> now
                jump || (nearZero && i == raw.lastIndex) -> 0L
                else -> step
            }
            if (jump && !reset) uncertain.add(i)
            if (reset || jump || (descending && !approachingZero && i < raw.lastIndex &&
                    abs(raw[i + 1]) < now && now > 0 && abs(raw[i + 1]) > 0)) events.add(i)
            values[i] = values[i - 1] + increment
            i++
        }
    }
}
