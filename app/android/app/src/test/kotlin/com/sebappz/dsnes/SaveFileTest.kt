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
