package com.sebappz.dsnes

import android.content.Context

/**
 * The picture mode chosen in the pause menu. It stays for the next games until the
 * shader in the app's settings is changed: the last of the two choices wins.
 */
class PictureMode(context: Context) {
    private val prefs = context.getSharedPreferences("picture", Context.MODE_PRIVATE)

    /** Preset id to start a game with, or null for none. [fromSettings]: the one in the settings. */
    fun startWith(fromSettings: String?): String? {
        val settings = fromSettings.orEmpty()
        if (prefs.getString(SETTINGS, null) != settings) {
            prefs.edit().putString(SETTINGS, settings).remove(CHOSEN).apply()
        }
        return prefs.getString(CHOSEN, settings).orEmpty().ifEmpty { null }
    }

    fun choose(id: String?) = prefs.edit().putString(CHOSEN, id.orEmpty()).apply()

    private companion object {
        const val SETTINGS = "settings"
        const val CHOSEN = "chosen"
    }
}
