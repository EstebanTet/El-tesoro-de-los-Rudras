package com.sebappz.dsnes

import android.graphics.Bitmap
import java.io.File
import java.nio.ByteBuffer

/** The picture the emulator leaves beside each state ("<state>.pic", dsnes_emu.cpp). */
object StatePicture {
    const val WIDTH = 256
    const val HEIGHT = 224

    fun of(state: File): Bitmap? {
        val file = File("${state.path}.pic")
        if (!file.exists() || file.length() != WIDTH * HEIGHT * 2L) return null
        return try {
            Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.RGB_565)
                .apply { copyPixelsFromBuffer(ByteBuffer.wrap(file.readBytes())) }
        } catch (_: java.io.IOException) {
            null
        }
    }
}
