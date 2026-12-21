package com.sebappz.dsnes

import android.content.Context
import android.net.Uri
import android.util.Log
import java.util.zip.ZipInputStream

/**
 * The game the library last started (in RetroArch or in the in-app
 * emulator), so the bottom screen can read graphics from the player's own
 * ROM (for example the SMRPG party sprites). Only the content URI
 * from the library is kept; the ROM is read on request and never copied.
 */
object LastGame {
    private const val TAG = "DSnesLastGame"
    private const val PREFS = "dsnes_last_game"
    private val ROM_IN_ZIP = setOf("sfc", "smc", "swc", "fig")

    /** Largest SNES ROM plus a copier header. */
    private const val MAX_SIZE = 8 * 1024 * 1024 + 512

    fun remember(context: Context, uri: String, zip: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("uri", uri).putBoolean("zip", zip).apply()
    }

    /** The ROM bytes without a 512-byte copier header, or null. */
    fun readRom(context: Context): ByteArray? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val uri = prefs.getString("uri", null) ?: return null
        val zip = prefs.getBoolean("zip", false)
        return try {
            val bytes = context.contentResolver.openInputStream(Uri.parse(uri))?.use { input ->
                if (!zip) {
                    input.readBytes()
                } else {
                    ZipInputStream(input.buffered()).use { z ->
                        var out: ByteArray? = null
                        while (out == null) {
                            val e = z.nextEntry ?: break
                            val ext = e.name.substringAfterLast('.', "").lowercase()
                            if (!e.isDirectory && ext in ROM_IN_ZIP) out = z.readBytes()
                        }
                        out
                    }
                }
            } ?: return null
            if (bytes.size > MAX_SIZE) return null
            if (bytes.size % 1024 == 512) bytes.copyOfRange(512, bytes.size) else bytes
        } catch (e: Exception) {
            Log.w(TAG, "Could not read the last game", e)
            null
        }
    }
}
