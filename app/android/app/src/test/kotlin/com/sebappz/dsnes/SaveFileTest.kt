package com.sebappz.dsnes

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.io.File

class SaveFileTest {
    private val good = ByteArray(SaveFile.SIZE) { (it % 7).toByte() }

    @Test
    fun onlyASaveOfThisGame() {
        assertNull(SaveFile.problem(good))
        assertEquals(SaveFile.Problem.NOT_A_SAVE, SaveFile.problem(ByteArray(0)))
        assertEquals(SaveFile.Problem.NOT_A_SAVE, SaveFile.problem(good + 1))
        assertEquals(SaveFile.Problem.EMPTY, SaveFile.problem(ByteArray(SaveFile.SIZE) { -1 }))
    }

    @Test
    fun takesTheOnesOfOtherEmulators() {
        assertArrayEquals(good, SaveFile.of(good))
        assertArrayEquals(good, SaveFile.of(good.copyOf(32 * 1024)))               // filled with zeros
        assertArrayEquals(good, SaveFile.of(good + ByteArray(24 * 1024) { -1 }))   // or with FF
        assertArrayEquals(good, SaveFile.of(good + good))
        assertArrayEquals(good, SaveFile.of(ByteArray(512) + good))
        val other = ByteArray(16 * 1024) { (it % 251).toByte() }
        assertEquals(SaveFile.Problem.NOT_A_SAVE, SaveFile.problem(SaveFile.of(other)))
        assertEquals(SaveFile.Problem.THE_GAME, SaveFile.problem(SaveFile.of(ByteArray(1 shl 20).also { "RUDORA NO HIHOU".toByteArray().copyInto(it, 0xFFC0) })))
    }

    @Test
    fun replacingKeepsTheOneThatWasThere() {
        val dir = File.createTempFile("save", "").apply { delete(); mkdirs() }
        val save = File(dir, "a/Game.srm")
        SaveFile.replace(save, good)
        val other = good.reversedArray()
        SaveFile.replace(save, other)
        assertArrayEquals(other, save.readBytes())
        assertArrayEquals(good, File("${save.path}.before").readBytes())
        assertEquals(2, save.parentFile!!.list()!!.size)
        dir.deleteRecursively()
    }

    @Test
    fun aHugeFileIsNotReadWhole() {
        val endless = object : java.io.InputStream() {
            override fun read() = 1
            override fun read(b: ByteArray, off: Int, len: Int) = len
        }
        assertEquals(SaveFile.Problem.NOT_A_SAVE, SaveFile.problem(SaveFile.read(endless)))
    }
}
