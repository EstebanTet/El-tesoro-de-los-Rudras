package com.sebappz.dsnes

import java.io.File

/** The game's own save, as other emulators keep it: the 8 KB of the cartridge, in a .srm file. */
object SaveFile {
    const val SIZE = 8192
    private const val MOST = 1 shl 20

    enum class Problem { NOT_A_SAVE, EMPTY }

    fun problem(bytes: ByteArray): Problem? = when {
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
