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
        val before = prefs.getString(SETTINGS, null)
        if (before == null && settings.isEmpty()) {
            prefs.edit().putString(SETTINGS, settings).putString(CHOSEN, FIRST).apply()
        } else if (before != settings) {
            prefs.edit().putString(SETTINGS, settings).remove(CHOSEN).apply()
        }
        return prefs.getString(CHOSEN, settings).orEmpty().ifEmpty { null }
    }

    fun choose(id: String?) = prefs.edit().putString(CHOSEN, id.orEmpty()).apply()

    /** Maps of Rudra no Hihou in 16:9. */
    var wideMaps: Boolean
        get() = prefs.getBoolean(WIDE, true)
        set(on) = prefs.edit().putBoolean(WIDE, on).apply()

    /** Faces of the panel painted, or the figures of the menu. */
    var paintedFaces: Boolean
        get() = prefs.getBoolean(FACES, true)
        set(on) = prefs.edit().putBoolean(FACES, on).apply()

    /** How much the floating button shows, in percent. */
    var buttonOpacity: Int
        get() = prefs.getInt(BUTTON, 35)
        set(percent) = prefs.edit().putInt(BUTTON, percent).apply()

    /** The same for the disk that saves and loads; 0: it is not shown. */
    var diskOpacity: Int
        get() = prefs.getInt(DISK, 35)
        set(percent) = prefs.edit().putInt(DISK, percent).apply()

    /** On going to another app, the game stays in a small window. */
    var floats: Boolean
        get() = prefs.getBoolean(FLOATS, true)
        set(on) = prefs.edit().putBoolean(FLOATS, on).apply()

    /** The two screens change places at once, without the cards. */
    var plainSwap: Boolean
        get() = prefs.getBoolean(PLAIN_SWAP, false)
        set(on) = prefs.edit().putBoolean(PLAIN_SWAP, on).apply()

    /** Where the swipe that changes the screens may start. */
    var swipeZone: SwipeZone
        get() = SwipeZone.entries.getOrElse(prefs.getInt(SWIPE, -1)) { SwipeZone.NORMAL }
        set(zone) = prefs.edit().putInt(SWIPE, zone.ordinal).apply()

    companion object {
        private const val SWIPE = "swipeZone"
        val OPACITIES = listOf(10, 20, 35, 50, 75, 100)
        private const val FLOATS = "floats"
        private const val DISK = "diskOpacity"
        private const val PLAIN_SWAP = "plainSwap"
        private const val BUTTON = "buttonOpacity"
        private const val FACES = "paintedFaces"
        private const val WIDE = "wideMaps"
        private const val SETTINGS = "settings"
        private const val CHOSEN = "chosen"

        /** Mode of the very first game: sharp, even pixels. */
        private const val FIRST = "bundled/pixel-aa"
    }
}
