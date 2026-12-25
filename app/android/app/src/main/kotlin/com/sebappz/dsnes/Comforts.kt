package com.sebappz.dsnes

import android.content.Context

/** Changes that make playing easier, off as in the original unless they say so. */
class Comforts(context: Context) {
    enum class Kind(val key: String, val fallback: String, val byDefault: Boolean = false) {
        MORE_ITEMS("emu_comfort_items", "More than nine of each item (the rest goes to a reserve)"),
        MORE_MANTRAS("emu_comfort_mantras", "More than 32 mantras (the rest goes to a reserve)"),
        AUTO_BATTLE("emu_comfort_battle", "Automatic battle (stops when someone is below 25 % HP)"),
        RUN("emu_comfort_run", "Always run with the gamepad (hold B to walk)", true),
        AUTOSAVE("emu_comfort_save", "Save by itself on changing place", true),
        TOWN_MAP("emu_comfort_town", "Whole map of the towns on entering them", true),
        RECAP("emu_comfort_recap", "Remind me where I was after a day without playing", true),
        ENEMY_LIFE("emu_comfort_foe_life", "Reveal the enemies' life bars", true),
        ENEMY_WEAKNESS("emu_comfort_foe_weak", "Reveal the enemies' weaknesses", true),
        ENEMY_NUMBERS("emu_comfort_numbers", "Numbers beside the enemies' life bars", true),
    }

    /** Of the dialogue. The order is that of dsnes_emu.cpp. */
    enum class TextSpeed(val key: String, val fallback: String) {
        ORIGINAL("emu_text_original", "Original"),
        FAST("emu_text_fast", "Fast"),
        VERY_FAST("emu_text_very_fast", "Very fast"),
        AT_ONCE("emu_text_at_once", "All at once"),
    }

    private val prefs = context.getSharedPreferences("comforts", Context.MODE_PRIVATE)

    operator fun get(kind: Kind) = prefs.getBoolean(kind.name, kind.byDefault)
    operator fun set(kind: Kind, on: Boolean) = prefs.edit().putBoolean(kind.name, on).apply()

    /** Until 1.5.3 it was only on or off. */
    var textSpeed: TextSpeed
        get() = prefs.getString(TEXT_SPEED, null)?.let { name -> TextSpeed.entries.firstOrNull { it.name == name } }
            ?: if (prefs.getBoolean("FAST_TEXT", false)) TextSpeed.FAST else TextSpeed.ORIGINAL
        set(speed) = prefs.edit().putString(TEXT_SPEED, speed.name).apply()

    /** Of the game: 1, 2 or 3 times. */
    var gameSpeed: Int
        get() = prefs.getInt(GAME_SPEED, 1).coerceIn(1, MOST_SPEED)
        set(speed) = prefs.edit().putInt(GAME_SPEED, speed).apply()

    companion object {
        const val MOST_SPEED = 3
        private const val GAME_SPEED = "game_speed"
        private const val TEXT_SPEED = "text_speed"

        /** $C0:2DFA: a letter each frame, as with the button held. */
        val FAST_TEXT_CODE = 0xC02DFA to 0xD080
    }
}
