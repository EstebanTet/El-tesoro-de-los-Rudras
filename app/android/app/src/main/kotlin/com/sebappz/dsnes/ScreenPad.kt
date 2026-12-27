package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot

/** How big the buttons of [ScreenPad] are. */
enum class PadSize(val key: String, val fallback: String, val times: Float) {
    SMALL("emu_pad_small", "Small", .85f),
    NORMAL("emu_pad_normal", "Normal", 1f),
    BIG("emu_pad_big", "Big", 1.2f),
}

/**
 * Where the buttons go in a screen of [w] x [h], in pixels, and which ones a finger presses. The disk keeps the upper
 * left corner, and the lower right one is free, to swipe up from it.
 */
class PadLayout(w: Float, h: Float, size: Float) {
    class Key(val bit: Int, val label: String, val x: Float, val y: Float, val halfW: Float, val halfH: Float)

    val unit = minOf(h / 10f, w / 16f) * size
    val crossX = 1.9f * unit
    val crossY = minOf(h * .62f, h - 3.1f * unit)
    val reach = 1.5f * unit

    val keys = buildList {
        val u = unit
        val x = w - 1.9f * u
        add(Key(X, "X", x, crossY - u, .5f * u, .5f * u))
        add(Key(A, "A", x + u, crossY, .5f * u, .5f * u))
        add(Key(B, "B", x, crossY + u, .5f * u, .5f * u))
        add(Key(Y, "Y", x - u, crossY, .5f * u, .5f * u))
        val top = crossY - 2.75f * u
        add(Key(L, "L", 1.4f * u, top, 1.1f * u, .4f * u))
        add(Key(R, "R", w - 1.4f * u, top, 1.1f * u, .4f * u))
        val low = minOf(crossY + 2.4f * u, h - .45f * u)
        add(Key(SELECT, "Select", 1.15f * u, low, .85f * u, .32f * u))
        add(Key(START, "Start", 3.05f * u, low, .85f * u, .32f * u))
    }

    /** Whether what ends at [bottom], under the disk, leaves the L button alone. */
    fun roomOverL(bottom: Float) = keys.first { it.bit == L }.let { bottom <= it.y - it.halfH }

    fun onCross(x: Float, y: Float) = maxOf(abs(x - crossX), abs(y - crossY)) <= reach * 1.1f

    /** The bits under a finger; 0 where there is no button. One that began [onCross] steers it further out too. */
    fun at(x: Float, y: Float, steering: Boolean): Int {
        if (steering) {
            val dx = x - crossX
            val dy = y - crossY
            return if (hypot(dx, dy) < unit * .25f) 0 else direction(Math.toDegrees(atan2(dy.toDouble(), dx.toDouble())))
        }
        // The nearest, with some room around: a thumb does not look.
        return keys.map { it to maxOf(abs(x - it.x) - it.halfW, abs(y - it.y) - it.halfH) }
            .minBy { it.second }.takeIf { it.second <= unit * .22f }?.let { 1 shl it.first.bit } ?: 0
    }

    companion object {
        // libretro's RETRO_DEVICE_ID_JOYPAD_*
        const val B = 0
        const val Y = 1
        const val SELECT = 2
        const val START = 3
        const val UP = 4
        const val DOWN = 5
        const val LEFT = 6
        const val RIGHT = 7
        const val A = 8
        const val X = 9
        const val L = 10
        const val R = 11

        /** For an angle where 0 is right and 90 down. The characters go in four directions: diagonals are narrow. */
        fun direction(degrees: Double): Int {
            val a = ((degrees % 360) + 360) % 360
            var bits = 0
            if (a < 45 + DIAGONAL || a > 315 - DIAGONAL) bits = bits or (1 shl RIGHT)
            if (a > 45 - DIAGONAL && a < 135 + DIAGONAL) bits = bits or (1 shl DOWN)
            if (a > 135 - DIAGONAL && a < 225 + DIAGONAL) bits = bits or (1 shl LEFT)
            if (a > 225 - DIAGONAL && a < 315 + DIAGONAL) bits = bits or (1 shl UP)
            return bits
        }

        private const val DIAGONAL = 10.0
    }
}

/**
 * The game's buttons on the screen, for whoever wants them instead of touching the picture: it keeps every touch, also
 * those beside the buttons. [onButtons] gets those held, as bits.
 */
@SuppressLint("ViewConstructor")
class ScreenPad(context: Context, private val onButtons: (Int) -> Unit) : View(context) {
    var size = PadSize.NORMAL
        set(value) {
            field = value
            arrange()
        }

    private var pad = PadLayout(1f, 1f, 1f)
    private val steering = HashMap<Int, Boolean>()
    private var held = 0

    private val idle = GameStyle.box(context)
    private val lit = GameStyle.box(context, selected = true)
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = GameStyle.headingFont(context)
        textAlign = Paint.Align.CENTER
    }
    private val path = Path()

    private fun arrange() {
        if (width > 0) pad = PadLayout(width.toFloat(), height.toFloat(), size.times)
        invalidate()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) = arrange()

    fun release() {
        steering.clear()
        removeCallbacks(letGo)
        wanted = 0
        apply(0)
    }

    private var wanted = 0
    private var since = 0L
    private val letGo = Runnable { apply(wanted) }

    /** What is pressed stays long enough for the game to see it, however short the touch. */
    private fun hold(bits: Int) {
        wanted = bits
        removeCallbacks(letGo)
        val left = since + SHORTEST_MS - SystemClock.uptimeMillis()
        if (held and bits.inv() == 0 || left <= 0) return apply(bits)
        apply(bits or held)
        postDelayed(letGo, left)
    }

    private fun apply(bits: Int) {
        if (bits == held) return
        if (bits and held.inv() != 0) {
            since = SystemClock.uptimeMillis()
            performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        }
        held = bits
        onButtons(bits)
        invalidate()
    }

    private fun box(canvas: Canvas, x: Float, y: Float, halfW: Float, halfH: Float, on: Boolean) {
        val picture = if (on) lit else idle
        picture.setBounds((x - halfW).toInt(), (y - halfH).toInt(), (x + halfW).toInt(), (y + halfH).toInt())
        picture.draw(canvas)
        text.color = if (on) GameStyle.GOLD else GameStyle.TEXT
    }

    override fun onDraw(canvas: Canvas) {
        val u = pad.unit
        for ((i, bit) in listOf(PadLayout.UP, PadLayout.DOWN, PadLayout.LEFT, PadLayout.RIGHT).withIndex()) {
            val dx = if (i == 2) -1 else if (i == 3) 1 else 0
            val dy = if (i == 0) -1 else if (i == 1) 1 else 0
            val x = pad.crossX + dx * u
            val y = pad.crossY + dy * u
            box(canvas, x, y, .5f * u, .5f * u, held and (1 shl bit) != 0)
            val s = .2f * u
            path.rewind()
            path.moveTo(x + dx * s, y + dy * s)
            path.lineTo(x - dx * s - dy * s, y - dy * s - dx * s)
            path.lineTo(x - dx * s + dy * s, y - dy * s + dx * s)
            path.close()
            canvas.drawPath(path, text)
        }
        for (key in pad.keys) {
            box(canvas, key.x, key.y, key.halfW, key.halfH, held and (1 shl key.bit) != 0)
            text.textSize = if (key.label.length > 1) .24f * u else .42f * u
            canvas.drawText(key.label, key.x, key.y - (text.ascent() + text.descent()) / 2, text)
        }
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val action = event.actionMasked
        if (action == MotionEvent.ACTION_DOWN) steering.clear()
        if (action == MotionEvent.ACTION_CANCEL) {
            release()
            return true
        }
        val lifted = if (action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_POINTER_UP) event.actionIndex else -1
        var bits = 0
        for (i in 0 until event.pointerCount) {
            val id = event.getPointerId(i)
            if (i == lifted) {
                steering.remove(id)
                continue
            }
            val x = event.getX(i)
            val y = event.getY(i)
            bits = bits or pad.at(x, y, steering.getOrPut(id) { pad.onCross(x, y) })
        }
        if (bits != 0) parent?.requestDisallowInterceptTouchEvent(true)  // it is not the swipe that changes the screens
        hold(bits)
        return true
    }

    private companion object {
        /** Four frames. The game does not look at the buttons in all of them. */
        const val SHORTEST_MS = 67L
    }
}
