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

    /** Puts the game where the emulator can open it. The same fields as a library scan, or null. */
    fun describe(context: Context): Map<String, Any?>? {
        val names = context.assets.list(DIR).orEmpty()
        val versions = RudraVersions(context)
        names.filter(RudraVersions::isPatchName).forEach { patch ->
            versions.keepPatch(patch, context.assets.open("$DIR/$patch").use { it.readBytes() })
        }
        val name = names.firstOrNull(::isRom) ?: return kept(context)
        // Not in the backup of the device: it stays in this app.
        val rom = File(context.noBackupFilesDir, name)
        val bytes = context.assets.open("$DIR/$name").use { it.readBytes() }
        if (!rom.exists() || !rom.readBytes().contentEquals(bytes)) {
            val part = File(rom.path + ".part")
            part.writeBytes(bytes)
            check(part.renameTo(rom)) { "Could not write $rom" }
        }
        return fields(rom)
    }

    /** That of a private build, over which one of those that are shared has been installed. */
    private fun kept(context: Context) = context.noBackupFilesDir.listFiles()?.firstOrNull { isRom(it.name) }?.let(::fields)

    private fun isRom(name: String) = RomFile.extension(name) in setOf("sfc", "smc")

    private fun fields(rom: File) = mapOf(
        "name" to rom.name,
        "ext" to RomFile.extension(rom.name),
        "uri" to Uri.fromFile(rom).toString(),
        "size" to rom.length(),
        "isGame" to true,
    )
}
