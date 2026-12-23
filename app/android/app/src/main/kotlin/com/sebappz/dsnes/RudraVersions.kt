package com.sebappz.dsnes

import android.content.Context
import java.io.File
import java.io.InputStream
import java.util.zip.ZipInputStream

/** Android side of [RudraRom]: the patches found in the ROM folder and the chosen language. */
class RudraVersions(private val context: Context) {
    companion object {
        const val MAX_PATCH_BYTES = 8L * 1024 * 1024
        private const val PREFS = "rudra"
        private const val LANGUAGE = "language"
        private const val PLAYING = "playing"

        /** Only patches named after the game are kept, whatever their folder. */
        fun isPatchName(name: String): Boolean {
            val lower = name.lowercase()
            return RomFile.extension(lower) in setOf("ips", "bps") && ("rudra" in lower || "rudora" in lower || "rnh" in lower)
        }

        private const val MAX_ENTRIES = 40

        /** The patches inside a zip, as their authors give them: name and contents. */
        fun patchesInZip(input: InputStream): List<Pair<String, ByteArray>> = ZipInputStream(input).use { zip ->
            val found = mutableListOf<Pair<String, ByteArray>>()
            repeat(MAX_ENTRIES) {
                val e = zip.nextEntry ?: return found
                val name = e.name.substringAfterLast('/')
                if (e.isDirectory || !isPatchName(name)) return@repeat
                val bytes = zip.readNBytesOrLess(MAX_PATCH_BYTES.toInt() + 1)
                if (bytes.size <= MAX_PATCH_BYTES) found += name to bytes
            }
            found
        }

        private fun InputStream.readNBytesOrLess(most: Int): ByteArray {
            val out = java.io.ByteArrayOutputStream()
            val part = ByteArray(64 * 1024)
            while (out.size() < most) {
                val n = read(part, 0, minOf(part.size, most - out.size()))
                if (n < 0) break
                out.write(part, 0, n)
            }
            return out.toByteArray()
        }
    }

    private val prefs get() = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private val patchDir get() = File(context.filesDir, "rudra/patches").apply { mkdirs() }

    fun keepPatch(name: String, bytes: ByteArray) =
        File(patchDir, name.replace(Regex("[^A-Za-z0-9._-]"), "_")).writeBytes(bytes)

    fun remember(language: RudraRom.Language) {
        prefs.edit().putString(LANGUAGE, language.code).apply()
    }

    /** The language of a restored backup. Written at once: the app is closed right after. */
    fun restored(code: String) {
        if (RudraRom.Language.entries.none { it.code == code }) return
        prefs.edit().putString(LANGUAGE, code).putString(PLAYING, code).commit()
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
        val chosen = RudraRom.choose(versions.keys, prefs.getString(LANGUAGE, null), java.util.Locale.getDefault().language)
        return File(rom.parentFile, RudraRom.fileName(chosen))
    }

    /** Languages ready next to [rom], as written by [prepare]. */
    fun available(rom: File): Map<RudraRom.Language, File> {
        val ready = RudraRom.Language.entries
            .associateWith { File(rom.parentFile, RudraRom.fileName(it)) }
            .filterValues { it.exists() }
        return when {
            rom in ready.values -> ready
            // Without patches it plays under its own name.
            RudraRom.isJapanese(rom.readBytes()) -> mapOf(RudraRom.Language.JA to rom)
            else -> emptyMap()
        }
    }

    /** The language played last, for the app's own pages. */
    var playing: String?
        get() = prefs.getString(PLAYING, null)
        set(code) = prefs.edit().putString(PLAYING, code).apply()
}
