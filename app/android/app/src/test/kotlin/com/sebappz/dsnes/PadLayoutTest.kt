package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PadLayoutTest {
    private val screens = listOf(2400f to 1080f, 1920f to 1080f, 1240f to 1080f, 2208f to 1768f, 1080f to 810f)

    @Test
    fun everyButtonIsInsideAndIsTheOnePressed() {
        for ((w, h) in screens) for (size in PadSize.entries) {
            val pad = PadLayout(w, h, size.times)
            for (key in pad.keys) {
                assertTrue("${key.label} $w $h $size", key.x - key.halfW >= 0 && key.x + key.halfW <= w && key.y - key.halfH >= 0 && key.y + key.halfH <= h)
                for (dx in -1..1) for (dy in -1..1) {
                    val x = key.x + dx * key.halfW * .9f
                    val y = key.y + dy * key.halfH * .9f
                    assertTrue(!pad.onCross(x, y))
                    assertEquals(1 shl key.bit, pad.at(x, y, false))
                }
            }
        }
    }

    @Test
    fun theMiddleAndTheLowerRightCornerAreForThePicture() {
        for ((w, h) in screens) {
            val pad = PadLayout(w, h, 1f)
            for ((x, y) in listOf(w / 2 to h / 2, w / 2 to h * .9f, w - 10f to h - 10f)) assertTrue(!pad.onCross(x, y) && pad.at(x, y, false) == 0)
        }
    }

    @Test
    fun theShortcutGoesUnderTheDiskOnlyWithRoomOverL() {
        assertTrue(PadLayout(960f, 411f, 1f).roomOverL(98f))
        assertTrue(!PadLayout(800f, 320f, 1.2f).roomOverL(98f))
    }

    @Test
    fun directions() {
        val u = 1 shl PadLayout.UP
        val d = 1 shl PadLayout.DOWN
        val l = 1 shl PadLayout.LEFT
        val r = 1 shl PadLayout.RIGHT
        for ((angle, bits) in listOf(0 to r, 30 to r, 45 to (r or d), 90 to d, 135 to (d or l), 180 to l, 225 to (l or u), 270 to u, 315 to (u or r), -30 to r, 330 to r)) {
            assertEquals("$angle", bits, PadLayout.direction(angle.toDouble()))
        }
    }
}
