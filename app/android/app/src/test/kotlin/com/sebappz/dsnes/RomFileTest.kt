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
        assertEquals("Game.SFC", RomFile.nameInZip(zip("readme.txt", "roms/Game.SFC")))
    }

    @Test
    fun aZipWithoutARomHasNoName() {
        assertNull(RomFile.nameInZip(zip("photo.jpg", "notes.txt")))
        assertNull(RomFile.nameInZip("not a zip".byteInputStream()))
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
