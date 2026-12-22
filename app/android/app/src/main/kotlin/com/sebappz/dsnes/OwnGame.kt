package com.sebappz.dsnes

import android.content.Context
import android.net.Uri
import java.io.File

/**
 * The game inside a private build (`-P ownGame`, see build.gradle.kts). The app that is
 * shared has none, and asks for a folder. With patches only, it asks for the ROM alone.
 */
object OwnGame {
    private const val DIR = "juego"

    /** The box art inside, if there is one. */
    fun keepCover(context: Context): Boolean {
        val image = context.assets.list(DIR).orEmpty().firstOrNull(CoverArt::isImage) ?: return false
        context.assets.open("$DIR/$image").use { CoverArt(context).keep(it) }
        return true
    }

    /** Puts the game where the emulator can open it. The same fields as a library scan, or null. */
    fun describe(context: Context): Map<String, Any?>? {
        val names = context.assets.list(DIR).orEmpty()
        val versions = RudraVersions(context)
        names.filter(RudraVersions::isPatchName).forEach { patch ->
            versions.keepPatch(patch, context.assets.open("$DIR/$patch").use { it.readBytes() })
        }
        keepCover(context)
        val name = names.firstOrNull { RomFile.extension(it) in setOf("sfc", "smc") } ?: return null
        // Not in the backup of the device: it stays in this app.
        val rom = File(context.noBackupFilesDir, name)
        val bytes = context.assets.open("$DIR/$name").use { it.readBytes() }
        if (!rom.exists() || !rom.readBytes().contentEquals(bytes)) {
            val part = File(rom.path + ".part")
            part.writeBytes(bytes)
            check(part.renameTo(rom)) { "Could not write $rom" }
        }
        return mapOf(
            "name" to name,
            "ext" to RomFile.extension(name),
            "uri" to Uri.fromFile(rom).toString(),
            "size" to rom.length(),
            "isGame" to true,
        )
    }
}
