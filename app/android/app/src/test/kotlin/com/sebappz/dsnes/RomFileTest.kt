package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class RomFileTest {
    @Test
    fun theCoverIsAnImageWithTheRightName() {
        assertEquals(0, CoverArt.rank("Rudra no Hihou (Japan).png"))
        assertEquals(2, CoverArt.rank("Carátula.JPG"))
        assertNull(CoverArt.rank("rudra.sfc"))
        assertNull(CoverArt.rank("otra cosa.jpg"))
    }

    private fun zip(vararg names: String) = ByteArrayOutputStream().also { out ->
        ZipOutputStream(out).use { z ->
            names.forEach {
                z.putNextEntry(ZipEntry(it))
                z.write(1)
                z.closeEntry()
            }
        }
    }.toByteArray().inputStream()

    @Test
    fun findsTheRomInAZip() {
        assertEquals("Game.SFC", RomFile.lookInZip(zip("readme.txt", "roms/Game.SFC"))?.name)
    }

    @Test
    fun aZipWithoutARomHasNoName() {
        assertNull(RomFile.lookInZip(zip("photo.jpg", "notes.txt")))
        assertNull(RomFile.lookInZip("not a zip".byteInputStream()))
    }

    @Test
    fun tellsTheGameByWhatTheRomSays() {
        fun rom(title: String, header: Int = 0) =
            ByteArray(0x20000 + header).also { title.toByteArray().copyInto(it, 0xFFC0 + header) }.inputStream()
        assertTrue(RomFile.look(null, rom("RUDORA NO HIHOU")).isRudra)
        assertTrue(RomFile.look(null, rom("RUDRA AGTP", header = 512)).isRudra)
        assertFalse(RomFile.look(null, rom("ANOTHER GAME")).isRudra)
        assertFalse(RomFile.look(null, "short".byteInputStream()).isRudra)
    }

    @Test
    fun acceptsTheExtensionsTheLibraryScans() {
        assertTrue(RomFile.isSupportedName("Game (USA).sfc"))
        assertTrue(RomFile.isSupportedName("Game.SMC"))
        assertTrue(RomFile.isSupportedName("Game.zip"))
    }

    @Test
    fun refusesWhatIsNotARom() {
        assertFalse(RomFile.isSupportedName("Game.srm"))
        assertFalse(RomFile.isSupportedName("manual.pdf"))
        assertFalse(RomFile.isSupportedName("movie.mp4"))
        assertFalse(RomFile.isSupportedName("noextension"))
    }

    @Test
    fun extensionIsLowerCaseAndEmptyWithoutADot() {
        assertEquals("sfc", RomFile.extension("A.SFC"))
        assertEquals("", RomFile.extension("noextension"))
    }
}
