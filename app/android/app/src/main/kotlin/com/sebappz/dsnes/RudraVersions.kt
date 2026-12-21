package com.sebappz.dsnes

import android.content.Context
import java.io.File

/** Android side of [RudraRom]: the patches found in the ROM folder and the chosen language. */
class RudraVersions(private val context: Context) {
    companion object {
        const val MAX_PATCH_BYTES = 8L * 1024 * 1024
        private const val PREFS = "rudra"
        private const val LANGUAGE = "language"

        /** Only patches named after the game are kept, whatever their folder. */
        fun isPatchName(name: String): Boolean {
            val lower = name.lowercase()
            return RomFile.extension(lower) in setOf("ips", "bps") && ("rudra" in lower || "rudora" in lower)
        }
    }

    private val prefs get() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val patchDir get() = File(context.filesDir, "rudra/patches").apply { mkdirs() }

    fun keepPatch(name: String, bytes: ByteArray) =
        File(patchDir, name.replace(Regex("[^A-Za-z0-9._-]"), "_")).writeBytes(bytes)

    fun remember(language: RudraRom.Language) {
        prefs.edit().putString(LANGUAGE, language.code).apply()
    }

    /**
     * Writes next to the Japanese [rom] one ROM per language and returns the one to
     * start; any other ROM is returned as it is. The names differ on purpose: battery
     * saves and states follow the ROM's name, and the text codes of a save are not the
     * same in every language.
     */
    fun prepare(rom: File): File {
        val data = rom.readBytes()
        if (!RudraRom.isJapanese(data)) return rom
        val patches = patchDir.listFiles().orEmpty().sorted().map { it.readBytes() }
        val versions = RudraRom.versions(data, patches)
        if (versions.size < 2) return rom
        versions.forEach { (language, bytes) -> File(rom.parentFile, RudraRom.fileName(language)).writeBytes(bytes) }
        val device = context.resources.configuration.locales[0].language
        val chosen = RudraRom.choose(versions.keys, prefs.getString(LANGUAGE, null), device)
        return File(rom.parentFile, RudraRom.fileName(chosen))
    }

    /** Languages ready next to [rom], as written by [prepare]. */
    fun available(rom: File): Map<RudraRom.Language, File> = RudraRom.Language.entries
        .associateWith { File(rom.parentFile, RudraRom.fileName(it)) }
        .filterValues { it.exists() }
}
