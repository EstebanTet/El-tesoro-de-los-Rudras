package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test

class PortraitLayoutTest {
    // A 1080x2400 phone with a 110 px camera cutout.
    private val w = 1080
    private val h = 2400
    private val cut = 110
    private val pad = PortraitLayout.padHeight(w, h, cut) // 648

    @Test
    fun defaultWithoutPanel() {
        val l = PortraitLayout.of(w, h, cut, padShown = true, panel = false)
        assertEquals(648, pad)
        // Pad above a 7% margin, picture centered between the cutout and it.
        assertEquals(h - 168, l.padBottom)
        assertEquals(h - 168 - pad, l.padTop)
        assertEquals(cut, l.gameTop)
        assertEquals(l.padTop, l.gameBottom)
        assertEquals(0, l.panelBottom - l.panelTop)
    }

    @Test
    fun defaultWithPanel() {
        val l = PortraitLayout.of(w, h, cut, padShown = true, panel = true)
        assertEquals(cut, l.gameTop)
        assertEquals(cut + 810, l.gameBottom)
        assertEquals(l.gameBottom, l.panelTop)
        assertEquals(l.padTop, l.panelBottom)
    }

    @Test
    fun noPadCentersInTheWholeHeight() {
        val l = PortraitLayout.of(w, h, cut, padShown = false, panel = false)
        assertEquals(cut, l.gameTop)
        assertEquals(h, l.gameBottom)
        assertEquals(0, l.padBottom - l.padTop)
    }

    @Test
    fun customPositionsStayOnScreen() {
        val l = PortraitLayout.of(w, h, cut, padShown = true, panel = true, gameTop = 0.3f, padTop = 0.5f)
        assertEquals(720, l.gameTop)
        assertEquals(720 + 810, l.gameBottom)
        assertEquals(1200, l.padTop)
        assertEquals(1200 + pad, l.padBottom)
        // The pad covers the picture: the panel gets the room under it.
        assertEquals(l.gameBottom, l.panelTop)
        assertEquals(h, l.panelBottom)

        val clamped = PortraitLayout.of(w, h, cut, padShown = true, panel = false, gameTop = 0f, padTop = 1f)
        assertEquals(cut, clamped.gameTop) // not under the camera
        assertEquals(h, clamped.padBottom) // not past the bottom
        assertEquals(clamped.gameBottom, clamped.panelBottom) // no panel
    }

    @Test
    fun padRightUnderThePictureLetsThePanelGoUnderIt() {
        // Default picture, pad moved up just under it: no strip of panel.
        val gb = cut + 810
        val l = PortraitLayout.of(w, h, cut, padShown = true, panel = true, padTop = (gb + 60f) / h)
        assertEquals(gb, l.panelTop)
        assertEquals(h, l.panelBottom)
        assertEquals(true, l.padOverlaps)

        // Pad moved over the picture: same.
        val over = PortraitLayout.of(w, h, cut, padShown = true, panel = true, padTop = 0.2f)
        assertEquals(h, over.panelBottom)
        assertEquals(true, over.padOverlaps)
    }

    @Test
    fun defaultPadDoesNotOverlap() {
        assertEquals(false, PortraitLayout.of(w, h, cut, padShown = true, panel = true).padOverlaps)
        assertEquals(false, PortraitLayout.of(w, h, cut, padShown = true, panel = false).padOverlaps)
        assertEquals(false, PortraitLayout.of(w, h, cut, padShown = false, panel = true).padOverlaps)
    }

    @Test
    fun customPadBelowThePictureLeavesThePanelBetween() {
        val l = PortraitLayout.of(w, h, cut, padShown = true, panel = true, gameTop = 0.05f, padTop = 0.7f)
        assertEquals(l.gameBottom, l.panelTop)
        assertEquals(l.padTop, l.panelBottom)
    }
}
