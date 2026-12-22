package com.sebappz.dsnes

import java.io.InputStream
import java.util.zip.ZipInputStream

/** What counts as a SNES ROM, and which ones are this game. */
object RomFile {
    val EXTENSIONS = setOf("sfc", "smc", "zip")
    val IN_ZIP = setOf("sfc", "smc", "swc", "fig")

    /** Entries of a zip looked at before giving up on finding a ROM. */
    private const val MAX_ENTRIES = 8

    fun extension(name: String): String = name.substringAfterLast('.', "").lowercase()

    fun isSupportedName(name: String): Boolean = extension(name) in EXTENSIONS

    /** A ROM looked at without reading it whole: its [name] inside a zip, and whether it is this game. */
    class Look(val name: String?, val isRudra: Boolean)

    fun look(name: String?, rom: InputStream): Look {
        val start = ByteArray(RudraRom.LOOK_BYTES)
        var n = 0
        while (n < start.size) {
            val read = rom.read(start, n, start.size - n)
            if (read < 0) break
            n += read
        }
        return Look(name, RudraRom.isRudraStart(start.copyOf(n)))
    }

    /** The first ROM among the first entries of a zip. */
    fun lookInZip(input: InputStream): Look? = ZipInputStream(input).use { zip ->
        repeat(MAX_ENTRIES) {
            val e = zip.nextEntry ?: return null
            if (!e.isDirectory && extension(e.name) in IN_ZIP) return look(e.name.substringAfterLast('/'), zip)
        }
        null
    }
}
