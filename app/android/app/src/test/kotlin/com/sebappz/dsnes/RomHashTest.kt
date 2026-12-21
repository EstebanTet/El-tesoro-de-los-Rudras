package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * Vectors from rcheevos test/hash/test_rc_hash_rom.c (SNES), with the test
 * data generator `fill_image` from test/hash/hash_data.c ported as is.
 */
class RomHashTest {

    private fun fillImage(total: Int): ByteArray {
        val out = ByteArray(total)
        var size = total.toLong()
        var seed = (size xor (size shr 8) xor ((size - 1) * 25387)).toInt()
        var i = 0
        while (size > 0) {
            var count: Int
            val value: Int
            when (seed and 0xFF) {
                0 -> {
                    count = (((seed shr 8) and 0x3F).toLong() and (size and 0x0F).inv()).toInt()
                    if (count == 0) count = 1
                    value = 0
                }
                1 -> { count = ((seed shr 8) and 0x07) + 1; value = (seed shr 16) and 0xFF }
                2 -> { count = ((seed shr 8) and 0x03) + 1; value = ((seed shr 16) and 0xFF) xor 0xFF }
                3 -> { count = ((seed shr 8) and 0x03) + 1; value = ((seed shr 16) and 0xFF) xor 0xA5 }
                4 -> { count = ((seed shr 8) and 0x03) + 1; value = ((seed shr 16) and 0xFF) xor 0xC3 }
                5 -> { count = ((seed shr 8) and 0x03) + 1; value = ((seed shr 16) and 0xFF) xor 0x96 }
                6, 7 -> { count = ((seed shr 8) and 0x03) + 1; value = ((seed shr 16) and 0xFF) xor 0x78 }
                else -> { count = 1; value = ((seed shr 8) xor (seed shr 16)) and 0xFF }
            }
            do {
                out[i++] = value.toByte()
                size--
                count--
            } while (size > 0 && count > 0)
            seed = (seed * 0x41C64E6D + 12345) and 0x7FFFFFFF
        }
        return out
    }

    private fun hash(bytes: ByteArray) = RomHash.snes(bytes.inputStream(), bytes.size.toLong())

    @Test
    fun plainRom() {
        assertEquals("68f0f13b598e0b66461bc578375c3888", hash(fillImage(524288)))
    }

    @Test
    fun copierHeaderIsSkipped() {
        assertEquals("258c93ebaca1c3f488ab48218e5e8d38", hash(fillImage(524288 + 512)))
    }

    @Test
    fun zipHashesTheRomInside() {
        val rom = fillImage(524288)
        val zip = ByteArrayOutputStream().also { bos ->
            ZipOutputStream(bos).use { z ->
                z.putNextEntry(ZipEntry("readme.txt")); z.write("hi".toByteArray()); z.closeEntry()
                z.putNextEntry(ZipEntry("Game (USA).sfc")); z.write(rom); z.closeEntry()
            }
        }.toByteArray()
        assertEquals("68f0f13b598e0b66461bc578375c3888", RomHash.snesInZip(zip.inputStream()))
    }
}
