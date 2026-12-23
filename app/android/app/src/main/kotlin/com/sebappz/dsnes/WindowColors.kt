package com.sebappz.dsnes

import android.content.Context

/**
 * The colours of the game's own windows: dialogue, menus and battles (dsnes_tint_line in
 * wide_map.cpp). Dark ones inside and pale letters, so that any two can be read together.
 */
class WindowColors(context: Context) {
    enum class Inside(val key: String, val fallback: String, val rgb: Int) {
        ORIGINAL("emu_color_blue", "Blue (original)", 0x180873),
        RED("emu_color_red", "Burgundy", 0x6A1220),
        GREEN("emu_color_green", "Forest green", 0x0E4A24),
        VIOLET("emu_color_violet", "Violet", 0x4A1A62),
        TEAL("emu_color_teal", "Teal", 0x0C4450),
        BROWN("emu_color_brown", "Brown", 0x4A2E14),
        GREY("emu_color_grey", "Grey", 0x3A3E4A),
        BLACK("emu_color_black", "Black", 0x141418),
    }

    enum class Letters(val key: String, val fallback: String, val rgb: Int) {
        ORIGINAL("emu_color_white", "White (original)", 0xDEDEDE),
        CREAM("emu_color_cream", "Cream", 0xF8E8B0),
        GOLD("emu_color_gold", "Gold", 0xF8D858),
        ORANGE("emu_color_orange", "Orange", 0xF8B870),
        PINK("emu_color_pink", "Pink", 0xF8B0C8),
        GREEN("emu_color_lime", "Light green", 0x90E8A0),
        SKY("emu_color_sky", "Sky blue", 0x98DCF8),
    }

    private val prefs = context.getSharedPreferences("windows", Context.MODE_PRIVATE)

    var inside: Inside
        get() = prefs.getString(INSIDE, null).let { name -> Inside.entries.firstOrNull { it.name == name } ?: Inside.ORIGINAL }
        set(color) = prefs.edit().putString(INSIDE, color.name).apply()

    var letters: Letters
        get() = prefs.getString(LETTERS, null).let { name -> Letters.entries.firstOrNull { it.name == name } ?: Letters.ORIGINAL }
        set(color) = prefs.edit().putString(LETTERS, color.name).apply()

    /** For the core: -1 leaves the game's own. */
    val insideCode get() = inside.let { if (it == Inside.ORIGINAL) -1 else it.rgb }
    val lettersCode get() = letters.let { if (it == Letters.ORIGINAL) -1 else it.rgb }

    private companion object {
        const val INSIDE = "inside"
        const val LETTERS = "letters"
    }
}
