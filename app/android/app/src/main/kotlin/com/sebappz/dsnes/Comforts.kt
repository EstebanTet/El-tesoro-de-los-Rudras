package com.sebappz.dsnes

import android.content.Context

/** Changes that make playing easier, off as in the original unless they say so. */
class Comforts(context: Context) {
    enum class Kind(val key: String, val fallback: String, val byDefault: Boolean = false) {
        FAST_TEXT("emu_comfort_text", "Fast text, without holding A"),
        MORE_ITEMS("emu_comfort_items", "More than nine of each item (the rest goes to a reserve)"),
        AUTO_BATTLE("emu_comfort_battle", "Automatic battle (stops when someone is below 25 % HP)"),
        RUN("emu_comfort_run", "Always run with the gamepad (hold B to walk)", true),
        FAIR_TURNS("emu_comfort_turns", "Battles without the slips of the translations (turns by speed; mantras do not change strength)", true),
        AUTOSAVE("emu_comfort_save", "Save by itself on changing place", true),
    }

    private val prefs = context.getSharedPreferences("comforts", Context.MODE_PRIVATE)

    operator fun get(kind: Kind) = prefs.getBoolean(kind.name, kind.byDefault)
    operator fun set(kind: Kind, on: Boolean) = prefs.edit().putBoolean(kind.name, on).apply()

    companion object {
        /** $C0:2DFA: a letter each frame, as with the button held. */
        val FAST_TEXT_CODE = 0xC02DFA to 0xD080
    }
}
