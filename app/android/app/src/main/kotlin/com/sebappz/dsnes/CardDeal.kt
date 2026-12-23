package com.sebappz.dsnes

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.os.Handler
import android.os.Looper
import android.view.Choreographer
import android.view.PixelCopy
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.animation.AccelerateDecelerateInterpolator
import kotlin.math.PI
import kotlin.math.sin

/**
 * Two screens that change places like the cards of a deck: the one in front slides aside and
 * goes behind the other. It covers the window with pictures of both while the real views are
 * changed under it. A screen not seen yet shows the back of its card.
 */
class CardDeal(
    context: Context,
    private val out: Bitmap?,
    private val into: Bitmap?,
    private val up: Boolean,
    /** Whether the game is the one that leaves this screen. */
    private val game: Boolean,
    /** What is seen beside its picture here. */
    private val beside: Int,
) : View(context) {
    private val moving = ValueAnimator.areAnimatorsEnabled() && !PictureMode(context).plainSwap

    private var t = 0f
    private val card = RectF()
    private val clip = Path()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val density = resources.displayMetrics.density

    init {
        isClickable = true  // nothing under it is touched meanwhile
    }

    /**
     * Moves the cards and calls [then]. A slow device skips no part of it: each frame goes on
     * a little at most. Not at all when switched off, here or for the whole system.
     */
    fun run(then: () -> Unit) {
        if (!moving) return then()
        val curve = AccelerateDecelerateInterpolator()
        var done = 0f
        var last = 0L
        val choreographer = Choreographer.getInstance()
        choreographer.postFrameCallback(object : Choreographer.FrameCallback {
            override fun doFrame(now: Long) {
                if (last != 0L) done += minOf((now - last) / 1e6f / DURATION_MS, MOST_A_FRAME)
                last = now
                t = curve.getInterpolation(minOf(done, 1f))
                invalidate()
                if (done < 1f && isAttachedToWindow) choreographer.postFrameCallback(this) else then()
            }
        })
    }

    /** Shows what is under it once [ready], or in any case after a while, and goes. */
    fun leave(ready: () -> Boolean, then: () -> Unit) {
        var left = 60
        val look = object : Runnable {
            override fun run() {
                if (!ready() && --left > 0) {
                    postDelayed(this, 50)
                    return
                }
                val fade = if (moving) 1L else 0L
                animate().alpha(0f).setDuration(140 * fade).setStartDelay(120 * fade).withEndAction {
                    (parent as? ViewGroup)?.removeView(this@CardDeal)
                    then()
                }.start()
            }
        }
        look.run()
    }

    override fun onDraw(canvas: Canvas) {
        canvas.drawColor(GameStyle.NIGHT)
        // The incoming card is behind for the first half.
        if (t < .5f) {
            draw(canvas, into, -1f)
            draw(canvas, out, 1f)
        } else {
            draw(canvas, out, 1f)
            draw(canvas, into, -1f)
        }
    }

    private fun draw(canvas: Canvas, picture: Bitmap?, side: Float) {
        val apart = sin(PI * t).toFloat()
        val w = width.toFloat()
        val h = height.toFloat()
        val scale = 1 - .34f * apart
        canvas.save()
        canvas.translate(w / 2 + side * apart * w * .24f, h / 2 + side * (if (up) -1 else 1) * apart * h * .09f)
        canvas.rotate(side * apart * 9f)
        canvas.scale(scale, scale)
        card.set(-w / 2, -h / 2, w / 2, h / 2)
        val round = 14 * density * apart
        paint.shader = null
        paint.style = Paint.Style.FILL
        paint.color = 0x70000000
        canvas.save()
        canvas.translate(6 * density * apart, 9 * density * apart)
        canvas.drawRoundRect(card, round, round, paint)
        canvas.restore()
        clip.rewind()
        clip.addRoundRect(card, round, round, Path.Direction.CW)
        canvas.save()
        canvas.clipPath(clip)
        if (picture != null) {
            canvas.drawColor(if ((side > 0) == game) beside else GameStyle.NIGHT)
            paint.color = -1
            val fit = minOf(w / picture.width, h / picture.height)
            canvas.drawBitmap(picture, null, RectF(-picture.width * fit / 2, -picture.height * fit / 2, picture.width * fit / 2, picture.height * fit / 2), paint)
        } else {
            back(canvas, w, h)
        }
        canvas.restore()
        paint.style = Paint.Style.STROKE
        for ((color, wide) in listOf(GameStyle.FRAME_DARK to 7f, GameStyle.FRAME to 4f)) {
            paint.color = color
            paint.strokeWidth = wide * density * apart
            if (apart > .02f) canvas.drawRoundRect(card, round, round, paint)
        }
        canvas.restore()
    }

    /** The back of the card: a lattice of diamonds in the colours of the game's windows. */
    private fun back(canvas: Canvas, w: Float, h: Float) {
        paint.shader = LinearGradient(0f, -h / 2, 0f, h / 2, GameStyle.NIGHT, GameStyle.INDIGO, Shader.TileMode.CLAMP)
        canvas.drawRect(card, paint)
        paint.shader = null
        val step = minOf(w, h) / 7
        val diamond = Path()
        val rows = (h / step).toInt() / 2 + 1
        val columns = (w / step).toInt() / 2 + 1
        for (r in -rows..rows) for (c in -columns..columns) {
            val x = c * step
            val y = r * step
            fun shape(size: Float) {
                diamond.rewind()
                diamond.moveTo(x, y - size)
                diamond.lineTo(x + size, y)
                diamond.lineTo(x, y + size)
                diamond.lineTo(x - size, y)
                diamond.close()
            }
            shape(step * .46f)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 1.5f * density
            paint.color = GameStyle.SELECTED
            canvas.drawPath(diamond, paint)
            shape(step * .14f)
            paint.style = Paint.Style.FILL
            paint.color = if ((r + c) % 2 == 0) GameStyle.GOLD else GameStyle.SKY
            canvas.drawPath(diamond, paint)
        }
    }

    companion object {
        private const val DURATION_MS = 620f
        private const val MOST_A_FRAME = .09f

        /** The picture of the first [SurfaceView] in [view], half its size; null if it has none. */
        fun shoot(view: View?, then: (Bitmap?) -> Unit) {
            val surface = view?.takeIf { it.isShown }?.let(::surfaceIn)
            if (surface == null || surface.width < 2 || surface.height < 2 || !surface.holder.surface.isValid) return then(null)
            val bitmap = Bitmap.createBitmap(surface.width / 2, surface.height / 2, Bitmap.Config.ARGB_8888)
            try {
                PixelCopy.request(surface, bitmap, { result -> then(bitmap.takeIf { result == PixelCopy.SUCCESS }) }, Handler(Looper.getMainLooper()))
            } catch (_: IllegalArgumentException) {
                then(null)
            }
        }

        /** A surface stays on screen when only a view around it is hidden: it has to be told too. */
        fun show(view: View, shown: Boolean) {
            view.visibility = if (shown) VISIBLE else GONE
            surfaceIn(view)?.visibility = if (shown) VISIBLE else GONE
        }

        private fun surfaceIn(view: View): SurfaceView? = when (view) {
            is SurfaceView -> view
            is ViewGroup -> (0 until view.childCount).firstNotNullOfOrNull { surfaceIn(view.getChildAt(it)) }
            else -> null
        }
    }
}
