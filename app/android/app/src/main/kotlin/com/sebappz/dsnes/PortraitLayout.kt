package com.sebappz.dsnes

/**
 * Where things go on a phone held upright, in pixels from the top of a
 * [w] x [h] window: the picture's area, the panel's and the on-screen pad's.
 *
 * Defaults: the picture starts below the camera cutout ([cutoutTop]); with
 * the game's panel it sits at the top, the panel under it and the pad at the
 * bottom; without one it is centered in the room above the pad. The pad
 * keeps a margin of 7% of the height under it.
 *
 * Settings → Controls → Adjust position can move the picture ([gameTop],
 * a fraction of the height) and the pad ([padTop], same), each kept on
 * screen; a negative value keeps the default. The pad may cover the picture
 * (it is drawn over it). The panel gets the room under the picture, up to
 * the pad; when the pad leaves it less than [MIN_PANEL] of the height, the
 * panel goes down to the bottom edge instead, under the pad (drawn lighter
 * there), rather than being squeezed into a strip.
 */
data class PortraitLayout(
    /** The picture is centered in [gameTop, gameBottom). */
    val gameTop: Int,
    val gameBottom: Int,
    /** The panel's area (empty when there is no panel). */
    val panelTop: Int,
    val panelBottom: Int,
    /** The pad's area (empty when it is hidden). */
    val padTop: Int,
    val padBottom: Int,
) {
    /** The pad covers part of the picture or of the panel. */
    val padOverlaps: Boolean
        get() = padBottom > padTop && (
            (padTop < gameBottom && padBottom > gameTop) ||
                (panelBottom > panelTop && padTop < panelBottom && padBottom > panelTop)
            )

    companion object {
        /** Smallest panel area above the pad, as a fraction of the height. */
        const val MIN_PANEL = 0.2f

        /** The panel's bottom: the pad's top, or the bottom edge if that is too tight. */
        private fun panelBottom(top: Int, padTop: Int, h: Int) =
            if (padTop - top >= (h * MIN_PANEL).toInt()) padTop else h

        /** The pad's height: what TouchControls needs for its 5.6 units. */
        fun padHeight(w: Int, h: Int, cutoutTop: Int) = minOf((h - cutoutTop) / 2, w * 3 / 5)

        fun of(
            w: Int,
            h: Int,
            cutoutTop: Int,
            padShown: Boolean,
            panel: Boolean,
            gameTop: Float = -1f,
            padTop: Float = -1f,
        ): PortraitLayout {
            val room = h - cutoutTop
            val ch = if (padShown) padHeight(w, h, cutoutTop) else 0
            val pt = when {
                !padShown -> h
                padTop >= 0f -> (padTop * h).toInt().coerceIn(0, h - ch)
                else -> h - h * 7 / 100 - ch
            }
            val pb = if (padShown) pt + ch else h
            if (gameTop >= 0f) {
                val gh = minOf(w * 3 / 4, room)
                val gt = (gameTop * h).toInt().coerceIn(cutoutTop, maxOf(cutoutTop, h - gh))
                val gb = gt + gh
                return if (panel) PortraitLayout(gt, gb, gb, panelBottom(gb, pt, h), pt, pb)
                else PortraitLayout(gt, gb, gb, gb, pt, pb)
            }
            if (!panel) return PortraitLayout(cutoutTop, pt, pt, pt, pt, pb)
            val gh = minOf(w * 3 / 4, room / 2)
            val gb = cutoutTop + gh
            return PortraitLayout(cutoutTop, gb, gb, panelBottom(gb, pt, h), pt, pb)
        }
    }
}
