package com.sebappz.dsnes

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class DsnesBackupTest {

    private fun zip(vararg files: Pair<String, String>): ByteArray {
        val out = ByteArrayOutputStream()
        ZipOutputStream(out).use { z ->
            for ((name, text) in files) {
                z.putNextEntry(ZipEntry(name))
                z.write(text.toByteArray())
                z.closeEntry()
            }
        }
        return out.toByteArray()
    }

    private fun code(block: () -> Unit): String {
        try {
            block()
        } catch (e: DsnesBackup.BackupError) {
            return e.code
        }
        fail("no error")
        return ""
    }

    @Test
    fun plainRoundTrip() {
        val z = zip("manifest.json" to "{}", "saves/Game.srm" to "save")
        val file = DsnesBackup.seal(z, null)
        assertFalse(DsnesBackup.isEncrypted(file))
        assertArrayEquals(z, DsnesBackup.open(file, null))
    }

    @Test
    fun passwordRoundTripAndWrongPassword() {
        val z = zip("manifest.json" to "{}")
        val file = DsnesBackup.seal(z, "secret")
        assertTrue(DsnesBackup.isEncrypted(file))
        assertArrayEquals(z, DsnesBackup.open(file, "secret"))
        assertEquals("needs_password", code { DsnesBackup.open(file, null) })
        assertEquals("bad_password", code { DsnesBackup.open(file, "Secret") })
    }

    @Test
    fun rejectsOtherFiles() {
        assertEquals("not_dsnes", code { DsnesBackup.isEncrypted("PK\u0003\u0004 not ours".toByteArray()) })
        val newer = DsnesBackup.seal(zip("manifest.json" to "{}"), null).also { it[7] = 9 }
        assertEquals("newer_format", code { DsnesBackup.isEncrypted(newer) })
        // A broken ZIP is refused, whether it fails to read or reads as empty.
        val broken = code { DsnesBackup.entries("garbage".toByteArray() + ByteArray(64)) }
        assertTrue(broken == "corrupt" || broken == "not_dsnes")
    }

    @Test
    fun keepsOnlyExpectedEntries() {
        val e = DsnesBackup.entries(
            zip(
                "manifest.json" to "{}",
                "saves/Game.srm" to "s",
                "states/Game.state1" to "t",
                "settings/GetStorage.gs" to "{}",
                "settings/evil.sh" to "x",
                "saves/../../shared_prefs/x.xml" to "x",
                "other/file" to "x",
            ),
        )
        assertEquals(
            setOf("manifest.json", "saves/Game.srm", "states/Game.state1", "settings/GetStorage.gs"),
            e.keys,
        )
    }

    @Test
    fun knowsTheLanguageItWasPlayedIn() {
        fun of(vararg files: Pair<String, String>) = DsnesBackup.language(files.associate { it.first to it.second.toByteArray() })
        val settings = """{"config":"{\"menusFollowGame\":true,\"gameLanguage\":\"es\"}"}"""
        assertEquals("es", of("settings/GetStorage.gs" to settings, "states/Rudra no Hihou [en].exit" to ""))
        val none = """{"config":"{\"gameLanguage\":null}"}"""
        assertEquals("ja", of("settings/GetStorage.gs" to none, "saves/Rudra no Hihou [ja].srm" to ""))
        assertEquals(null, of("saves/Rudra no Hihou [ja].srm" to "", "saves/Rudra no Hihou [es].srm" to ""))
        assertEquals(null, of("saves/Game.srm" to ""))
    }

    @Test
    fun countsStatesAndNotWhatGoesWithThem() {
        val names = listOf("G [es].state1", "G [es].state1.pic", "G [es].state1.sram", "G [es].auto0", "G [es].exit", "G [es].exit.sram")
        assertEquals(3, names.count(DsnesBackup::isState))
    }

    @Test
    fun needsManifest() {
        assertEquals("not_dsnes", code { DsnesBackup.entries(zip("saves/Game.srm" to "s")) })
    }
}
