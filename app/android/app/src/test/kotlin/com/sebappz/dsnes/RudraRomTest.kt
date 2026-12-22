package com.sebappz.dsnes

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class RudraRomTest {
    private fun bytes(vararg v: Int) = ByteArray(v.size) { v[it].toByte() }
    private val rom = "ABCDEFGH".toByteArray()

    private fun titled(title: String) = ByteArray(0x10000).also { title.toByteArray().copyInto(it, 0xFFC0) }
    private fun ips(vararg records: Int) = "PATCH".toByteArray() + bytes(*records) + "EOF".toByteArray()

    private fun bps(source: ByteArray, target: ByteArray, actions: ByteArray): ByteArray {
        fun le(v: Long) = ByteArray(4) { (v shr (8 * it)).toByte() }
        val body = "BPS1".toByteArray() + bytes(0x80 or source.size, 0x80 or target.size, 0x80) + actions +
            le(RomPatch.crc32(source)) + le(RomPatch.crc32(target))
        return body + le(RomPatch.crc32(body))
    }

    @Test
    fun ipsWritesRunsAndGrowsTheRom() {
        val patch = ips(0, 0, 1, 0, 2, 'x'.code, 'y'.code, 0, 0, 7, 0, 0, 0, 3, 'z'.code)
        assertEquals("AxyDEFGzzz", String(RomPatch.apply(rom, patch)))
        assertEquals("ABCDEFGH", String(rom))
    }

    @Test
    fun bpsUsesItsFourActions() {
        // Read 2 from the source, 1 from the patch, copy EF from the source, repeat the last byte 3 times.
        val target = "ABxEFFFF".toByteArray()
        val actions = bytes(0x84, 0x81, 'x'.code, 0x86, 0x88, 0x8B, 0x88)
        assertArrayEquals(target, RomPatch.apply(rom, bps(rom, target, actions)))
    }

    @Test
    fun badPatchesAreRefused() {
        val good = bps(rom, "ABxEFFFF".toByteArray(), bytes(0x84, 0x81, 'x'.code, 0x86, 0x88, 0x8B, 0x88))
        val other = "ABCDEFGX".toByteArray()
        listOf(rom to "hello".toByteArray(), rom to "PATCH".toByteArray(), other to good, rom to good.copyOf(good.size - 1))
            .forEach { (r, p) -> assertThrows(IllegalArgumentException::class.java) { RomPatch.apply(r, p) } }
    }

    @Test
    fun knowsTheGameByItsHeader() {
        assertTrue(RudraRom.isRudra(titled("RUDORA NO HIHOU")))
        assertTrue(RudraRom.isRudra(ByteArray(512) + titled("RUDRA AGTP V2.0")))
        assertFalse(RudraRom.isRudra(titled("SUPER METROID")))
        assertFalse(RudraRom.isRudra(ByteArray(10)))
        assertEquals(RudraRom.Language.ES, RudraRom.languageOf(titled("RUDRA AGTP V2.0")))
        assertNull(RudraRom.languageOf(titled("OTHER")))
    }

    @Test
    fun choosesTheSavedLanguageThenSpanish() {
        val all = RudraRom.Language.entries.toSet()
        assertEquals(RudraRom.Language.JA, RudraRom.choose(all, "ja"))
        assertEquals(RudraRom.Language.ES, RudraRom.choose(all, null))
        assertEquals(RudraRom.Language.ES, RudraRom.choose(all, "en"))  // a choice of earlier versions
        assertEquals(RudraRom.Language.JA, RudraRom.choose(setOf(RudraRom.Language.JA), "es"))
    }

    @Test
    fun cheatCodesBecomeOffsets() {
        assertEquals(listOf(0x0C08 to 0xE7, 0x0C09 to 3), Cheats.parseCodes("7E0C08E7+7E0C0903"))
        assertEquals(listOf(0xC2D38A to 0xA620, 0xC2D38B to 0x5F00, 1 to 2), Cheats.parseCodes("C2D38A:A65F>2000+7E000102"))
        assertNull(Cheats.parseCodes("C2D38A:A65F>20"))
        assertNull(Cheats.parseCodes("00800012"))
        assertNull(Cheats.parseCodes("7E0C08"))
        val list = listOf(Cheat("a", "A", listOf(1 to 2)), Cheat("b", "B", listOf(3 to 4, 5 to 6)))
        assertArrayEquals(intArrayOf(1, 2, 3, 4, 5, 6), Cheats.flatten(list))
    }
}
