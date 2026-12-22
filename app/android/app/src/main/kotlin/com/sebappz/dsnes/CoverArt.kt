package com.sebappz.dsnes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File

/** The drawing shown on opening the game, while the title screen is made. */
object CoverArt {
    /** Drawn for this app (tools/dibujo_portada.py); nothing in it comes from the game. */
    fun drawn(context: Context): Bitmap? = BitmapFactory.decodeResource(context.resources, R.drawable.cover_drawn)

    /** Until 1.4.0 the player's own image was kept here. */
    fun forgetOld(context: Context) {
        File(context.filesDir, "cover").delete()
    }
}
