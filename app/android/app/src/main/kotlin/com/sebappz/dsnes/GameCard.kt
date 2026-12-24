package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.TypedValue
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/** A saved game as the player knows it: whose device, when, who goes in the party and where. */
@SuppressLint("ViewConstructor")
class GameCard(context: Context, what: What) : LinearLayout(context) {
    class What(val title: String, val date: String, val looks: List<Int>, val party: String, val place: String)

    init {
        orientation = VERTICAL
        setPadding(dp(14f), dp(10f), dp(14f), dp(10f))
        line(what.title, 17f, GameStyle.GOLD)
        line(what.date, 14f, GameStyle.MUTED)
        val faces = what.looks.mapNotNull { face(context, it) }
        if (faces.isNotEmpty()) {
            addView(LinearLayout(context).apply {
                setPadding(0, dp(6f), 0, dp(6f))
                for (face in faces) addView(ImageView(context).apply {
                    setImageBitmap(face)
                    background = GameStyle.box(context)
                    val edge = dp(2.5f)
                    setPadding(edge, edge, edge, edge)
                }, LayoutParams(dp(48f), dp(60f)).apply { marginEnd = dp(6f) })
            })
        }
        line(what.party, 15f, GameStyle.TEXT)
        line(what.place, 14f, GameStyle.MUTED)
        chosen(false)
    }

    fun chosen(on: Boolean) {
        background = GameStyle.card(context, on)
    }

    private fun line(words: String, size: Float, color: Int) {
        if (words.isEmpty()) return
        addView(TextView(context).apply {
            text = words
            textSize = size
            setTextColor(color)
            typeface = GameStyle.font(context)
        }, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    private companion object {
        /** The same as in the panel (rudra_face.dart). */
        fun face(context: Context, look: Int): Bitmap? = runCatching {
            context.assets.open("flutter_assets/assets/faces/$look.webp").use(BitmapFactory::decodeStream)
        }.getOrNull()
    }
}
