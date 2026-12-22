package com.sebappz.dsnes

/**
 * Where things go on a phone held upright, in pixels from the top of a [w] x [h] window: the
 * picture under the camera cutout and the panel in what is left; without the panel, the
 * picture in the middle.
 */
data class PortraitLayout(
    /** The picture is centered in [gameTop, gameBottom). */
    val gameTop: Int,
    val gameBottom: Int,
    /** The panel's area (empty when there is no panel). */
    val panelTop: Int,
    val panelBottom: Int,
) {
    companion object {
        fun of(w: Int, h: Int, cutoutTop: Int, panel: Boolean): PortraitLayout {
            if (!panel) return PortraitLayout(cutoutTop, h, h, h)
            val bottom = cutoutTop + minOf(w * 3 / 4, (h - cutoutTop) / 2)
            return PortraitLayout(cutoutTop, bottom, bottom, h)
        }
    }
}
