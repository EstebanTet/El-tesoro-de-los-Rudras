package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test

class TouchControlsTest {
    private fun bits(vararg b: Int) = b.fold(0) { m, x -> m or (1 shl x) }

    @Test
    fun dpadDirectionsFromAngle() {
        // 0 = right, 90 = down (screen coordinates).
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(0.0))
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(20.0))
        assertEquals(bits(TouchControls.RIGHT, TouchControls.DOWN), TouchControls.dpadBits(45.0))
        assertEquals(bits(TouchControls.DOWN), TouchControls.dpadBits(90.0))
        assertEquals(bits(TouchControls.LEFT), TouchControls.dpadBits(180.0))
        assertEquals(bits(TouchControls.LEFT), TouchControls.dpadBits(-180.0))
        assertEquals(bits(TouchControls.UP), TouchControls.dpadBits(-90.0))
        assertEquals(bits(TouchControls.UP, TouchControls.RIGHT), TouchControls.dpadBits(-45.0))
        assertEquals(bits(TouchControls.UP, TouchControls.LEFT), TouchControls.dpadBits(225.0))
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(350.0))
        // Slice edges stay where they were: 22.5° off a straight direction.
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(22.0))
        assertEquals(bits(TouchControls.RIGHT, TouchControls.DOWN), TouchControls.dpadBits(23.0))
        assertEquals(bits(TouchControls.DOWN), TouchControls.dpadBits(68.0))
    }

    @Test
    fun wideDiagonals() {
        val w = TouchControls.WIDE_DIAGONAL
        // Diagonals reach 17.5° from a straight direction instead of 22.5°.
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(17.0, w))
        assertEquals(bits(TouchControls.RIGHT, TouchControls.DOWN), TouchControls.dpadBits(18.0, w))
        assertEquals(bits(TouchControls.RIGHT, TouchControls.DOWN), TouchControls.dpadBits(72.0, w))
        assertEquals(bits(TouchControls.DOWN), TouchControls.dpadBits(73.0, w))
        assertEquals(bits(TouchControls.DOWN, TouchControls.LEFT), TouchControls.dpadBits(110.0, w))
        assertEquals(bits(TouchControls.LEFT, TouchControls.UP), TouchControls.dpadBits(-120.0, w))
        assertEquals(bits(TouchControls.UP, TouchControls.RIGHT), TouchControls.dpadBits(-30.0, w))
        assertEquals(bits(TouchControls.UP), TouchControls.dpadBits(-90.0, w))
        assertEquals(bits(TouchControls.RIGHT), TouchControls.dpadBits(0.0, w))
        assertEquals(bits(TouchControls.LEFT), TouchControls.dpadBits(180.0, w))
    }
}
