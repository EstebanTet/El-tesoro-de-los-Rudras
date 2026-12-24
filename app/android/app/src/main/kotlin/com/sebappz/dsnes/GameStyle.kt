package com.sebappz.dsnes

import android.content.Context
import android.graphics.Typeface
import android.graphics.drawable.Drawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.util.TypedValue

/**
 * Look of the menus, after the game's own windows: deep blue with a pale bevelled frame on
 * olive stone. All drawn here, with nothing taken from the game. The same colours are in
 * lib/ui/app_theme.dart.
 */
object GameStyle {
    const val BACKDROP = 0xB8000018.toInt()
    const val NIGHT = 0xFF05052E.toInt()
    const val INDIGO = 0xFF21137A.toInt()
    const val SELECTED = 0xFF4A3FC4.toInt()
    const val FRAME = 0xFFC5C5B5.toInt()
    const val FRAME_DARK = 0xFF4A4636.toInt()
    const val STONE = 0xFF6B6B42.toInt()
    const val GOLD = 0xFFF2D45C.toInt()
    const val SKY = 0xFF8CCBFF.toInt()
    const val TEXT = 0xFFF4F4FA.toInt()
    const val MUTED = 0xFFB4B6D6.toInt()

    private val fonts = HashMap<String, Typeface>()

    /** Pixel letters like those of the game, for texts; the panel uses the same two fonts. */
    fun font(context: Context) = font(context, "PixelifySans")

    /** For titles and buttons. As wide as tall: it needs a smaller size. */
    fun headingFont(context: Context) = font(context, "TitulosPixel")

    private fun font(context: Context, name: String): Typeface = fonts.getOrPut(name) {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$name.ttf")
    }

    private fun px(context: Context, dp: Float) =
        TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, dp, context.resources.displayMetrics).toInt().coerceAtLeast(1)

    private fun layer(context: Context, radius: Float, vararg colors: Int) =
        GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, if (colors.size == 1) intArrayOf(colors[0], colors[0]) else colors)
            .apply { cornerRadius = px(context, radius).toFloat() }

    /** A window of the game's menus. */
    fun window(context: Context): Drawable = framed(
        context,
        listOf(STONE to 5f, FRAME_DARK to 1f, FRAME to 2f, FRAME_DARK to 1f),
        layer(context, 2f, NIGHT, INDIGO),
    )

    /** A small one, without the stone: buttons and boxes. */
    fun box(context: Context, selected: Boolean = false): Drawable = framed(
        context,
        listOf(FRAME_DARK to 1f, (if (selected) GOLD else FRAME) to 1.5f),
        if (selected) layer(context, 2f, INDIGO, SELECTED) else layer(context, 2f, NIGHT, INDIGO),
    )

    /** What a window of the game looks like in another colour. */
    fun sample(context: Context, color: Int, selected: Boolean): Drawable = framed(
        context,
        listOf(NIGHT to 2f, FRAME_DARK to 1f, (if (selected) GOLD else FRAME) to 1.5f),
        layer(context, 2f, color),
    )

    /** The chosen row of a list. */
    fun row(context: Context): Drawable = layer(context, 4f, SELECTED).apply { setStroke(px(context, 1f), FRAME) }

    /** A saved game, alone or beside another. */
    fun card(context: Context, chosen: Boolean): Drawable =
        (if (chosen) layer(context, 5f, INDIGO, SELECTED) else layer(context, 5f, NIGHT)).apply { setStroke(px(context, 2f), if (chosen) GOLD else SELECTED) }

    /** Rings from the outside in, each with its width in dp, and what is inside them. */
    private fun framed(context: Context, rings: List<Pair<Int, Float>>, inside: Drawable): Drawable {
        val layers = rings.map { (color, _) -> layer(context, 4f, color) as Drawable } + inside
        return LayerDrawable(layers.toTypedArray()).apply {
            // Paddings of the views are theirs, not the rings'.
            paddingMode = LayerDrawable.PADDING_MODE_STACK
            var inset = 0
            rings.forEachIndexed { i, (_, width) ->
                inset += px(context, width)
                setLayerInset(i + 1, inset, inset, inset, inset)
            }
        }
    }
}
