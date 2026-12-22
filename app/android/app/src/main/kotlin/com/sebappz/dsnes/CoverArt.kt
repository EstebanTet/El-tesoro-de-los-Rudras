package com.sebappz.dsnes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.io.InputStream

/**
 * The box art, shown on opening the game, while the title screen is made. It is an image
 * that the player keeps in the folder of the ROM; without it, the app's own drawing ([drawn]).
 */
class CoverArt(context: Context) {
    private val file = File(context.filesDir, "cover")

    fun keep(image: InputStream) {
        val new = File(file.path + ".new")
        new.outputStream().use { image.copyTo(it) }
        new.renameTo(file)
    }

    fun forget() {
        file.delete()
    }

    /** At most about [SIDE] pixels wide or tall; null without one or if it can't be read. */
    fun load(): Bitmap? {
        if (!file.exists()) return null
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, size)
        var step = 1
        while (maxOf(size.outWidth, size.outHeight) / step > SIDE) step *= 2
        return BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = step })
    }

    companion object {
        /** Drawn for this app (tools/dibujo_portada.py); nothing in it comes from the game. */
        fun drawn(context: Context): Bitmap? = BitmapFactory.decodeResource(context.resources, R.drawable.cover_drawn)

        private const val SIDE = 2400
        const val MAX_BYTES = 20L * 1024 * 1024
        private val IMAGES = setOf("jpg", "jpeg", "png", "webp")
        private val NAMES = listOf("rudra", "caratula", "carátula", "portada", "cover")

        fun isImage(name: String) = RomFile.extension(name) in IMAGES

        /** How much [name] looks like the box art of this game: 0 the most, null not at all. */
        fun rank(name: String): Int? {
            if (!isImage(name)) return null
            return NAMES.indexOfFirst { name.lowercase().contains(it) }.takeIf { it >= 0 }
        }
    }
}
