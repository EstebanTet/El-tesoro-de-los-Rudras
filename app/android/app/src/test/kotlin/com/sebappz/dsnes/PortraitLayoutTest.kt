package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test

class PortraitLayoutTest {
    // A 1080x2400 phone with a 110 px camera cutout.
    @Test
    fun thePanelTakesWhatThePictureLeaves() {
        assertEquals(PortraitLayout(110, 920, 920, 2400), PortraitLayout.of(1080, 2400, 110, panel = true))
    }

    @Test
    fun withoutPanelThePictureIsInTheMiddle() {
        val l = PortraitLayout.of(1080, 2400, 110, panel = false)
        assertEquals(110 to 2400, l.gameTop to l.gameBottom)
        assertEquals(0, l.panelBottom - l.panelTop)
    }

    @Test
    fun aSquareScreenKeepsHalfForEach() {
        assertEquals(PortraitLayout(0, 500, 500, 1000), PortraitLayout.of(1000, 1000, 0, panel = true))
    }

    @Test
    fun thePictureKeepsItsShape() {
        assertEquals(1440 to 1080, GamePicture.pictureSize(1920, 1080, 256))
        assertEquals(1920 to 1071, GamePicture.pictureSize(1920, 1080, 344))
        assertEquals(1080 to 810, GamePicture.pictureSize(1080, 2000, 256))
    }
}
