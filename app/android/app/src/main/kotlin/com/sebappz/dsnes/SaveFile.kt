package com.sebappz.dsnes

import java.io.File

/** The game's own save, as other emulators keep it: the 8 KB of the cartridge, in a .srm or .sav file. */
object SaveFile {
    const val SIZE = 8192
    private const val MOST = 1 shl 20

    enum class Problem { NOT_A_SAVE, EMPTY, THE_GAME }

    /**
     * The 8 KB inside what another emulator has written: some fill the file up to a larger
     * size, repeat them, or put the 512 bytes of a copier before. What it is comes from the
     * contents, whatever the name. Any other file comes back as it is, for [problem].
     */
    fun of(file: ByteArray): ByteArray {
        val bare = if (file.size % 1024 == 512) file.copyOfRange(512, file.size) else file
        if (bare.size < SIZE || bare.size > FILLED || bare.size % SIZE != 0) return file
        val save = bare.copyOf(SIZE)
        val rest = SIZE until bare.size
        val filled = rest.all { bare[it] == bare[bare.size - 1] } || rest.all { bare[it] == save[it % SIZE] }
        return if (filled) save else file
    }
    private const val FILLED = 256 * 1024

    fun problem(bytes: ByteArray): Problem? = when {
        RudraRom.isRudraStart(bytes) -> Problem.THE_GAME
        bytes.size != SIZE -> Problem.NOT_A_SAVE
        // A cartridge nobody has saved on yet: all its bytes are the same.
        bytes.all { it == bytes[0] } -> Problem.EMPTY
        else -> null
    }

    /** As much as makes it plain that it is not one. */
    fun read(input: java.io.InputStream): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val part = ByteArray(8192)
        while (out.size() < MOST) {
            val n = input.read(part)
            if (n < 0) break
            out.write(part, 0, n)
        }
        return out.toByteArray()
    }

    /** Puts [bytes] in the place of [save], which stays beside it as ".before". */
    fun replace(save: File, bytes: ByteArray) {
        save.parentFile?.mkdirs()
        if (save.exists()) save.copyTo(File("${save.path}.before"), overwrite = true)
        val temp = File("${save.path}.new")
        temp.writeBytes(bytes)
        if (!temp.renameTo(save)) {
            temp.delete()
            throw java.io.IOException("rename")
        }
    }
}
