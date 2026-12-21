package com.sebappz.dsnes

import java.io.InputStream
import java.security.MessageDigest
import java.util.zip.ZipInputStream

/**
 * RetroAchievements hash of a SNES ROM, as rcheevos computes it
 * (src/hash/rc_hash_rom.c `rc_hash_snes`, develop @ 5a109c7b63ee):
 * MD5 of the whole file, skipping a 512-byte copier header when
 * `size % 0x2000 == 512`, and at most MAX_BUFFER_SIZE (64 MiB) bytes.
 *
 * RetroArch hashes the content it loaded, so for a .zip it is the ROM
 * inside, not the zip file.
 */
object RomHash {
    const val MAX_BUFFER_SIZE = 64L * 1024 * 1024
    private const val HEADER = 512L
    private val ROM_IN_ZIP = setOf("sfc", "smc", "swc", "fig")

    /** [size] must be the exact byte count [input] will yield. */
    fun snes(input: InputStream, size: Long): String {
        val headered = size - (size / 0x2000) * 0x2000 == HEADER
        if (headered) skipFully(input, HEADER)
        val total = minOf(if (headered) size - HEADER else size, MAX_BUFFER_SIZE)
        return md5(input, total)
    }

    /**
     * Hash of the first SNES ROM inside a zip. The entry is buffered (SNES
     * ROMs are at most a few MB) because zip local headers may not carry
     * the size.
     */
    fun snesInZip(input: InputStream): String? {
        ZipInputStream(input).use { zip ->
            while (true) {
                val e = zip.nextEntry ?: return null
                val ext = e.name.substringAfterLast('.', "").lowercase()
                if (e.isDirectory || ext !in ROM_IN_ZIP) continue
                val bytes = zip.readBytes()
                return snes(bytes.inputStream(), bytes.size.toLong())
            }
        }
    }

    private fun md5(input: InputStream, count: Long): String {
        val md = MessageDigest.getInstance("MD5")
        val buf = ByteArray(64 * 1024)
        var left = count
        while (left > 0) {
            val n = input.read(buf, 0, minOf(buf.size.toLong(), left).toInt())
            if (n < 0) break
            md.update(buf, 0, n)
            left -= n
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun skipFully(input: InputStream, count: Long) {
        var left = count
        while (left > 0) {
            val s = input.skip(left)
            if (s <= 0) {
                if (input.read() < 0) return
                left--
            } else {
                left -= s
            }
        }
    }
}
