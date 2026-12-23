package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test

class SwipeTrackTest {
    /** A swipe on a screen 800 wide from [from] of the right side: (sideways, up, ms) in ten steps. */
    private fun swipe(from: Float, side: Float, up: Float, ms: Long, zone: SwipeZone = SwipeZone.NORMAL, onPanel: Boolean = false): Boolean? {
        val t = SwipeTrack()
        t.down(800 - from, 200f, 0, from, 800f, zone, onPanel)
        return (1..10).firstNotNullOfOrNull { t.move(800 - from + side * it / 10, 200 - up * it / 10, ms * it / 10) }
    }

    @Test
    fun upAndDown() {
        assertEquals(true, swipe(20f, 0f, 120f, 200))
        assertEquals(false, swipe(20f, 0f, -120f, 200))
        assertEquals(null, swipe(20f, 0f, 30f, 200))
    }

    @Test
    fun itMayStartFurtherInAndLean() {
        assertEquals(true, swipe(100f, -80f, 120f, 200))
        assertEquals(null, swipe(100f, 0f, 120f, 200, SwipeZone.NARROW))
        assertEquals(true, swipe(160f, 0f, 120f, 200, SwipeZone.WIDE))
        assertEquals(null, swipe(200f, 0f, 120f, 200, SwipeZone.WIDE))
        assertEquals(null, swipe(100f, -120f, 60f, 200))
    }

    @Test
    fun aBentSwipeCounts() {
        val t = SwipeTrack()
        t.down(780f, 300f, 0, 20f, 800f, SwipeZone.NORMAL, false)
        assertEquals(null, t.move(750f, 280f, 60))
        assertEquals(true, t.move(745f, 220f, 140))
    }

    @Test
    fun farFromTheEdgeASlowFingerLeadsTheCharacter() {
        assertEquals(null, swipe(100f, 0f, 60f, 2000))
        assertEquals(true, swipe(20f, 0f, 60f, 2000))
    }

    @Test
    fun onThePanelTheListsKeepTheirPlace() {
        assertEquals(null, swipe(100f, 0f, -120f, 200, onPanel = true))
        assertEquals(false, swipe(40f, 0f, -120f, 200, onPanel = true))
        assertEquals(false, swipe(75f, 0f, -120f, 200, onPanel = true))
        assertEquals(null, swipe(40f, 0f, -45f, 200, onPanel = true))
    }

    @Test
    fun fromTheTabsThePanelIsDrawnDownAnywhere() {
        fun from(y: Float, down: Float, onPanel: Boolean = true) = SwipeTrack().run {
            down(300f, y, 0, 500f, 800f, SwipeZone.NORMAL, onPanel)
            move(310f, y + down, 200)
        }
        assertEquals(false, from(50f, 80f))
        assertEquals(null, from(200f, 80f))
        assertEquals(null, from(80f, -70f))
        assertEquals(null, from(50f, 80f, onPanel = false))
    }

    @Test
    fun aThirdOfTheScreenAtMost() = assertEquals(100f, SwipeTrack.reach(300f, SwipeZone.WIDE, false), 0f)
}
