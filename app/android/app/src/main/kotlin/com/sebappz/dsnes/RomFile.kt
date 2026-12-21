package com.sebappz.dsnes

import java.io.InputStream
import java.util.zip.ZipInputStream

/** What counts as a SNES ROM when another app hands DSnes a file. */
object RomFile {
    val EXTENSIONS = setOf("sfc", "smc", "zip")
    val IN_ZIP = setOf("sfc", "smc", "swc", "fig")

    /** Entries of a zip looked at before giving up on finding a ROM. */
    private const val MAX_ENTRIES = 8

    fun extension(name: String): String = name.substringAfterLast('.', "").lowercase()

    fun isSupportedName(name: String): Boolean = extension(name) in EXTENSIONS

    /** Name, without folders, of the first ROM among the first entries of a zip. */
    fun nameInZip(input: InputStream): String? = ZipInputStream(input).use { zip ->
        repeat(MAX_ENTRIES) {
            val e = zip.nextEntry ?: return null
            if (!e.isDirectory && extension(e.name) in IN_ZIP) return e.name.substringAfterLast('/')
        }
        null
    }
}
