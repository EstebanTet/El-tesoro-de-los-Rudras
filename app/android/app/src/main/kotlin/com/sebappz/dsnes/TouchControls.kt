package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.hardware.input.InputManager
import android.view.HapticFeedbackConstants
import android.view.InputDevice
import android.view.MotionEvent
import android.view.View
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.min

/**
 * On-screen SNES controller for phones with no gamepad: D-pad on the left,
 * L / R in the top corners, ABXY on the right (X top, A right, B bottom,
 * Y left), Select / Start at the bottom centre. A pause button sits under L
 * and a fast-forward button (hold) under R; upright, both sit between L and R.
 *
 * With [diagonals], four arrows sit between the D-pad's arms and the
 * diagonals take a wider slice of the D-pad, so quick motions such as
 * down, down-forward, forward (fighting game specials) register.
 *
 * [onButtons] gets the libretro joypad bit mask on every change; [onFast]
 * the fast-forward state; [onPause] a tap on the pause button. Multi-touch:
 * each finger adds its button, and a finger can slide between buttons.
 */
@SuppressLint("ViewConstructor")
class TouchControls(
    context: Context,
    private val onButtons: (Int) -> Unit,
    private val onFast: (Boolean) -> Unit,
    private val onPause: () -> Unit,
    /** Upright phone: the controller has its own area under the game (and
     *  the panel), so it lays out as a pad instead of around the picture. */
    private val portrait: Boolean = false,
    /** Arrows between the D-pad's arms and wider diagonals. */
    private val diagonals: Boolean = true,
) : View(context) {

    companion object {
        // Colours as ARGB ints (unit tests have no android.graphics.Color).
        private const val IDLE = 0x33FFFFFF
        private val STROKE = 0x8CFFFFFF.toInt()
        private val TEXT = 0xCCFFFFFF.toInt()
        private val IDLE_OVERLAY = 0x1AFFFFFF
        private val STROKE_OVERLAY = 0x66FFFFFF
        private val TEXT_OVERLAY = 0x99FFFFFF.toInt()
        // libretro RETRO_DEVICE_ID_JOYPAD_* bits, as in EmulatorActivity.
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

        /** Pseudo bits for the two extra buttons (not sent to the core). */
        private const val PAUSE = 20
        private const val FAST = 21
        private const val CORE_MASK = (1 shl 12) - 1

        /** True when a real (not virtual) gamepad or joystick is connected. */
        fun gamepadConnected(): Boolean = InputDevice.getDeviceIds().any { id ->
            val d = InputDevice.getDevice(id) ?: return@any false
            !d.isVirtual && (
                d.sources and InputDevice.SOURCE_GAMEPAD == InputDevice.SOURCE_GAMEPAD ||
                    d.sources and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK
                )
        }

        /** Half the angle of each diagonal: 8 equal slices. */
        const val EVEN_DIAGONAL = 22.5

        /** Half the angle of each diagonal with the diagonal arrows: 55° per
         *  diagonal, 35° per straight direction. */
        const val WIDE_DIAGONAL = 27.5

        /**
         * The direction bits for a touch at angle [deg] (0 = right, 90 = down)
         * from the D-pad centre: 8 ways, a diagonal within [diagonalHalf]
         * degrees of 45°, 135°, 225° or 315°.
         */
        fun dpadBits(deg: Double, diagonalHalf: Double = EVEN_DIAGONAL): Int {
            val a = ((deg % 360) + 360) % 360
            val diag = ((a / 90).toInt() % 4) // 0: 0-90, 1: 90-180, 2: 180-270, 3: 270-360
            val fromDiag = Math.abs(a - (diag * 90 + 45))
            if (fromDiag <= diagonalHalf) {
                return when (diag) {
                    0 -> (1 shl RIGHT) or (1 shl DOWN)
                    1 -> (1 shl DOWN) or (1 shl LEFT)
                    2 -> (1 shl LEFT) or (1 shl UP)
                    else -> (1 shl UP) or (1 shl RIGHT)
                }
            }
            return when (((a + 45) / 90).toInt() % 4) {
                0 -> 1 shl RIGHT
                1 -> 1 shl DOWN
                2 -> 1 shl LEFT
                else -> 1 shl UP
            }
        }
    }

    private class Round(val bit: Int, val label: String, var x: Float = 0f, var y: Float = 0f, var r: Float = 0f)

    private val face = listOf(Round(X, "X"), Round(A, "A"), Round(B, "B"), Round(Y, "Y"))
    private val pause = Round(PAUSE, "❚❚")
    private val fastBtn = Round(FAST, "»")
    private val lRect = RectF()
    private val rRect = RectF()
    private val selectRect = RectF()
    private val startRect = RectF()
    private var dpadX = 0f
    private var dpadY = 0f
    private var dpadR = 0f
    private var unit = 0f

    /** Pointer id -> true when it went down on the D-pad. */
    private val onDpad = HashMap<Int, Boolean>()
    private var bits = 0

    private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        color = STROKE
    }
    private val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = TEXT
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
    }
    private val path = Path()

    private var idle = IDLE
    private val held = Color.argb(0x8C, 0xB3, 0x9D, 0xDB)

    /**
     * Upright, with the pad moved over the picture or the panel: lighter
     * buttons so what is under them shows through.
     */
    var overlay = false
        set(v) {
            if (field == v) return
            field = v
            idle = if (v) IDLE_OVERLAY else IDLE
            stroke.color = if (v) STROKE_OVERLAY else STROKE
            text.color = if (v) TEXT_OVERLAY else TEXT
            invalidate()
        }

    // ---- gamepad detection ----

    private val inputManager = context.getSystemService(InputManager::class.java)
    private val devices = object : InputManager.InputDeviceListener {
        override fun onInputDeviceAdded(deviceId: Int) = updateVisibility()
        override fun onInputDeviceRemoved(deviceId: Int) = updateVisibility()
        override fun onInputDeviceChanged(deviceId: Int) = updateVisibility()
    }

    /** The title screen is up: no pad over its options. */
    var away = false
        set(v) {
            field = v
            updateVisibility()
        }

    /** Shown only while no gamepad is connected. */
    fun updateVisibility() {
        val show = !gamepadConnected()
        visibility = if (!show) GONE else if (away) INVISIBLE else VISIBLE
        if (!show || away) clear()
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        inputManager?.registerInputDeviceListener(devices, null)
        updateVisibility()
    }

    override fun onDetachedFromWindow() {
        inputManager?.unregisterInputDeviceListener(devices)
        super.onDetachedFromWindow()
    }

    /** Releases every button (menu opened, gamepad connected). */
    fun clear() {
        onDpad.clear()
        if (bits != 0) setBits(0)
    }

    // ---- layout ----

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (portrait) layoutPortrait(w, h) else layoutLandscape(w, h)
        stroke.strokeWidth = unit * 0.04f
        text.textSize = unit * 0.42f
    }

    private fun placeFace(fx: Float, cy: Float) {
        val u = unit
        val off = 0.95f * u
        val br = 0.5f * u
        face[0].apply { x = fx; y = cy - off; r = br }
        face[1].apply { x = fx + off; y = cy; r = br }
        face[2].apply { x = fx; y = cy + off; r = br }
        face[3].apply { x = fx - off; y = cy; r = br }
    }

    /** Sideways: controls on both sides of the picture. */
    private fun layoutLandscape(w: Int, h: Int) {
        unit = min(h / 10f, w / 16f)
        val u = unit
        val cy = h * 0.64f
        dpadX = 1.9f * u
        dpadY = cy
        dpadR = 1.45f * u
        placeFace(w - 1.9f * u, cy)
        lRect.set(0.35f * u, 0.45f * u, 2.85f * u, 1.25f * u)
        rRect.set(w - 2.85f * u, 0.45f * u, w - 0.35f * u, 1.25f * u)
        pause.apply { x = 1.0f * u; y = 2.25f * u; r = 0.42f * u }
        fastBtn.apply { x = w - 1.0f * u; y = 2.25f * u; r = 0.42f * u }
        val sy = h - 0.55f * u
        selectRect.set(w / 2f - 2.3f * u, sy - 0.25f * u, w / 2f - 0.7f * u, sy + 0.25f * u)
        startRect.set(w / 2f + 0.7f * u, sy - 0.25f * u, w / 2f + 2.3f * u, sy + 0.25f * u)
    }

    /** Upright: a pad in its own area, 5.6 units tall, centred. */
    private fun layoutPortrait(w: Int, h: Int) {
        unit = min(w / 9.5f, h / 5.6f)
        val u = unit
        val top = (h - 5.6f * u) / 2
        lRect.set(0.4f * u, top + 0.35f * u, 2.9f * u, top + 1.1f * u)
        rRect.set(w - 2.9f * u, top + 0.35f * u, w - 0.4f * u, top + 1.1f * u)
        pause.apply { x = w / 2f - 0.8f * u; y = top + 0.72f * u; r = 0.38f * u }
        fastBtn.apply { x = w / 2f + 0.8f * u; y = top + 0.72f * u; r = 0.38f * u }
        val cy = top + 2.95f * u
        dpadX = maxOf(w * 0.24f, 1.7f * u)
        dpadY = cy
        dpadR = 1.45f * u
        placeFace(minOf(w * 0.76f, w - 1.7f * u), cy)
        val sy = top + 5.1f * u
        selectRect.set(w / 2f - 2.0f * u, sy - 0.25f * u, w / 2f - 0.4f * u, sy + 0.25f * u)
        startRect.set(w / 2f + 0.4f * u, sy - 0.25f * u, w / 2f + 2.0f * u, sy + 0.25f * u)
    }

    // ---- drawing ----

    private fun held(bit: Int) = bits and (1 shl bit) != 0

    override fun onDraw(canvas: Canvas) {
        val u = unit
        // D-pad: a plus sign, each arm lit while held.
        val arm = dpadR
        val half = 0.42f * u
        path.reset()
        path.moveTo(dpadX - half, dpadY - arm)
        path.lineTo(dpadX + half, dpadY - arm)
        path.lineTo(dpadX + half, dpadY - half)
        path.lineTo(dpadX + arm, dpadY - half)
        path.lineTo(dpadX + arm, dpadY + half)
        path.lineTo(dpadX + half, dpadY + half)
        path.lineTo(dpadX + half, dpadY + arm)
        path.lineTo(dpadX - half, dpadY + arm)
        path.lineTo(dpadX - half, dpadY + half)
        path.lineTo(dpadX - arm, dpadY + half)
        path.lineTo(dpadX - arm, dpadY - half)
        path.lineTo(dpadX - half, dpadY - half)
        path.close()
        fill.color = idle
        canvas.drawPath(path, fill)
        fill.color = held
        if (held(UP)) canvas.drawRect(dpadX - half, dpadY - arm, dpadX + half, dpadY - half, fill)
        if (held(DOWN)) canvas.drawRect(dpadX - half, dpadY + half, dpadX + half, dpadY + arm, fill)
        if (held(LEFT)) canvas.drawRect(dpadX - arm, dpadY - half, dpadX - half, dpadY + half, fill)
        if (held(RIGHT)) canvas.drawRect(dpadX + half, dpadY - half, dpadX + arm, dpadY + half, fill)
        canvas.drawPath(path, stroke)
        if (diagonals) {
            // An arrow in each corner between two arms, lit while that
            // diagonal is held.
            for ((sx, sy, pair) in listOf(
                Triple(1, 1, (1 shl RIGHT) or (1 shl DOWN)),
                Triple(-1, 1, (1 shl LEFT) or (1 shl DOWN)),
                Triple(-1, -1, (1 shl LEFT) or (1 shl UP)),
                Triple(1, -1, (1 shl RIGHT) or (1 shl UP)),
            )) {
                val k = 0.7071f // 1 / sqrt(2)
                val tip = 1.55f * u * k
                val base = 1.15f * u * k
                val wing = 0.28f * u * k
                path.reset()
                path.moveTo(dpadX + sx * tip, dpadY + sy * tip)
                path.lineTo(dpadX + sx * (base - wing), dpadY + sy * (base + wing))
                path.lineTo(dpadX + sx * (base + wing), dpadY + sy * (base - wing))
                path.close()
                fill.color = if (bits and pair == pair) held else idle
                canvas.drawPath(path, fill)
                canvas.drawPath(path, stroke)
            }
        }

        for (b in face + pause + fastBtn) {
            fill.color = if (held(b.bit)) held else idle
            canvas.drawCircle(b.x, b.y, b.r, fill)
            canvas.drawCircle(b.x, b.y, b.r, stroke)
            canvas.drawText(b.label, b.x, b.y - (text.ascent() + text.descent()) / 2, text)
        }
        pill(canvas, lRect, "L", held(L))
        pill(canvas, rRect, "R", held(R))
        val small = text.textSize
        text.textSize = u * 0.26f
        pill(canvas, selectRect, "SELECT", held(SELECT))
        pill(canvas, startRect, "START", held(START))
        text.textSize = small
    }

    private fun pill(canvas: Canvas, rect: RectF, label: String, on: Boolean) {
        val rad = rect.height() / 2
        fill.color = if (on) held else idle
        canvas.drawRoundRect(rect, rad, rad, fill)
        canvas.drawRoundRect(rect, rad, rad, stroke)
        canvas.drawText(label, rect.centerX(), rect.centerY() - (text.ascent() + text.descent()) / 2, text)
    }

    // ---- touch ----

    /** The buttons under one finger. */
    private fun hit(x: Float, y: Float, dpadFinger: Boolean): Int {
        val dx = x - dpadX
        val dy = y - dpadY
        val d = hypot(dx, dy)
        // A finger that started on the D-pad keeps steering it further out.
        val reach = if (dpadFinger) dpadR * 2.2f else dpadR * 1.25f
        if (d <= reach) {
            if (d < unit * 0.25f) return 0
            return dpadBits(
                Math.toDegrees(atan2(dy.toDouble(), dx.toDouble())),
                if (diagonals) WIDE_DIAGONAL else EVEN_DIAGONAL,
            )
        }
        if (dpadFinger) return 0
        // Face buttons: the nearest one, with a generous area so a thumb can
        // press two neighbours (e.g. B + Y) between them.
        var best: Round? = null
        var bestD = Float.MAX_VALUE
        for (b in face) {
            val bd = hypot(x - b.x, y - b.y)
            if (bd < bestD) { bestD = bd; best = b }
        }
        if (best != null && bestD <= best.r * 1.6f) {
            var m = 1 shl best.bit
            for (b in face) {
                if (b !== best && hypot(x - b.x, y - b.y) <= b.r * 1.15f) m = m or (1 shl b.bit)
            }
            return m
        }
        for (b in listOf(pause, fastBtn)) {
            if (hypot(x - b.x, y - b.y) <= b.r * 1.5f) return 1 shl b.bit
        }
        val pad = unit * 0.3f
        fun inside(r: RectF) = x >= r.left - pad && x <= r.right + pad && y >= r.top - pad && y <= r.bottom + pad
        if (inside(lRect)) return 1 shl L
        if (inside(rRect)) return 1 shl R
        if (inside(selectRect)) return 1 shl SELECT
        if (inside(startRect)) return 1 shl START
        return 0
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val upIndex = when (event.actionMasked) {
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL -> event.actionIndex
            else -> -1
        }
        if (event.actionMasked == MotionEvent.ACTION_CANCEL) onDpad.clear()
        var m = 0
        for (i in 0 until event.pointerCount) {
            val id = event.getPointerId(i)
            if (i == upIndex || event.actionMasked == MotionEvent.ACTION_CANCEL) {
                onDpad.remove(id)
                continue
            }
            val x = event.getX(i)
            val y = event.getY(i)
            val dpadFinger = onDpad.getOrPut(id) {
                hypot(x - dpadX, y - dpadY) <= dpadR * 1.25f
            }
            m = m or hit(x, y, dpadFinger)
        }
        setBits(m)
        return true
    }

    private fun setBits(m: Int) {
        if (m == bits) return
        val pressed = m and bits.inv()
        val before = bits
        bits = m
        if (pressed != 0) performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
        if ((before xor m) and CORE_MASK != 0) onButtons(m and CORE_MASK)
        if ((before xor m) and (1 shl FAST) != 0) onFast(m and (1 shl FAST) != 0)
        if (pressed and (1 shl PAUSE) != 0) onPause()
        invalidate()
    }
}
