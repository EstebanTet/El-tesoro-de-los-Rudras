package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.InputDevice
import android.view.MotionEvent
import android.view.SurfaceView
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup

/**
 * The game's picture, played with a finger on it (cpp/touch_play.h), and its floating buttons:
 * on a map, the one that opens the game's own menu; where there is a cursor, an arrow at the
 * lower right that goes back. Held, either opens the pause menu. They go away while a gamepad
 * is being used and come back with a touch. The disk, at the upper left, is always there.
 */
@SuppressLint("ViewConstructor", "ClickableViewAccessibility")
class GamePicture(
    context: Context,
    /** What (see TouchEvent in dsnes_emu.cpp) and where, from 0 to 1 across the picture. */
    private val onTouch: (Int, Float, Float) -> Unit,
    /** The disk: save or load a state. */
    onSave: () -> Unit,
    onPause: () -> Unit,
) : ViewGroup(context) {
    val surface = SurfaceView(context)
    private val button = MenuButton(context).apply {
        setOnClickListener { onTouch(MENU, 0f, 0f) }
        setOnLongClickListener { onPause(); true }
        visibility = GONE
    }
    private val back = BackBox(context) { onTouch(MENU, 0f, 0f) }.apply {
        setOnLongClickListener { onPause(); true }
        visibility = GONE
    }
    private val disk = DiskButton(context).apply {
        setOnClickListener { onSave() }
        setOnLongClickListener { onPause(); true }
        visibility = GONE
    }
    private var begun = false
    private var fingers = false

    /** What there is on screen, from nativePlace. */
    var place = 0
        set(value) {
            if (field == value) return
            field = value
            showButtons()
        }

    /** In a small window over other apps nothing can be touched. */
    var floating = false
        set(value) {
            field = value
            showButtons()
        }

    private fun showButtons() {
        val begun = begun && !floating
        button.visibility = if (begun && fingers && place == ON_MAP) VISIBLE else GONE
        back.visibility = if (begun && fingers && place == WITH_CURSOR) VISIBLE else GONE
        disk.visibility = if (begun && diskOpacity > 0) VISIBLE else GONE
    }

    /** How much the button shows, in percent; it is always whole while it is touched. */
    var buttonOpacity = 100
        set(value) {
            field = value
            button.rest = value / 100f
            back.rest = value / 100f
        }

    /** The same for the disk; 0 takes it away. */
    var diskOpacity = 100
        set(value) {
            field = value
            disk.rest = value / 100f
            showButtons()
        }

    /** Width of the frames in the game's pixels: 256, more with the maps in 16:9. */
    var baseWidth = 256
        set(value) {
            if (field == value) return
            field = value
            requestLayout()
        }

    private fun dp(v: Float) = (v * resources.displayMetrics.density).toInt()

    init {
        addView(surface)
        addView(button)
        addView(back)
        addView(disk)
    }

    /** The game has begun: before, there is nothing to open. */
    fun begin() {
        begun = true
        fingers = !gamepadConnected()
        showButtons()
    }

    fun padUsed() {
        fingers = false
        showButtons()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(MeasureSpec.getSize(widthMeasureSpec), MeasureSpec.getSize(heightMeasureSpec))
        val (w, h) = pictureSize(measuredWidth, measuredHeight, baseWidth)
        surface.measure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY))
        val side = MeasureSpec.makeMeasureSpec(dp(BUTTON), MeasureSpec.EXACTLY)
        button.measure(side, side)
        disk.measure(side, side)
        back.measure(MeasureSpec.makeMeasureSpec(dp(BackBox.WIDTH), MeasureSpec.EXACTLY), side)
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val w = r - l
        val h = b - t
        val x = (w - surface.measuredWidth) / 2
        val y = (h - surface.measuredHeight) / 2
        surface.layout(x, y, x + surface.measuredWidth, y + surface.measuredHeight)
        // Beside the picture if there is room, or on its corner.
        val side = button.measuredWidth
        val margin = dp(10f)
        val left = if (x >= side + 2 * margin) (x - side) / 2 else margin
        button.layout(left, h - margin - side, left + side, h - margin)
        disk.layout(left, margin, left + side, margin + side)
        val wide = back.measuredWidth
        val right = if (x >= wide + 2 * margin) w - (x - wide) / 2 else w - margin
        back.layout(right - wide, h - margin - side, right, h - margin)
    }

    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var downX = 0f
    private var downY = 0f
    private var waiting = false  // near the edge: it may be the swipe that changes the screens
    private val sendDown = Runnable {
        if (waiting) {
            waiting = false
            send(DOWN, downX, downY)
        }
    }

    private fun send(what: Int, x: Float, y: Float) {
        if (surface.width <= 0 || surface.height <= 0) return
        onTouch(what, (x - surface.left) / surface.width, (y - surface.top) / surface.height)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x
        val y = event.y
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                fingers = true
                showButtons()
                if (x < surface.left || x >= surface.right || y < surface.top || y >= surface.bottom) return false
                downX = x
                downY = y
                waiting = true
                if (EdgeSwipe.starts(this, x)) postDelayed(sendDown, EDGE_WAIT_MS) else sendDown.run()
            }
            MotionEvent.ACTION_MOVE -> when {
                !waiting -> send(MOVE, x, y)
                Math.abs(x - downX) + Math.abs(y - downY) > slop -> removeCallbacks(sendDown)  // decided when it ends
            }
            MotionEvent.ACTION_UP -> {
                removeCallbacks(sendDown)
                sendDown.run()
                send(MOVE, x, y)
                send(UP, x, y)
            }
            MotionEvent.ACTION_CANCEL -> {
                removeCallbacks(sendDown)
                waiting = false
                send(FORGET, x, y)
            }
        }
        return true
    }

    /** A drawing in squares on a window of the game's. */
    private abstract class PixelButton(context: Context) : View(context) {
        protected val paint = Paint().apply { color = GameStyle.TEXT }

        init {
            background = GameStyle.box(context)
            isHapticFeedbackEnabled = true
        }

        var rest = 1f
            set(value) {
                field = value
                alpha = value
            }

        override fun setPressed(pressed: Boolean) {
            super.setPressed(pressed)
            alpha = if (pressed) 1f else rest
        }
    }

    /** Three lines. */
    private class MenuButton(context: Context) : PixelButton(context) {
        init {
            contentDescription = "≡"
        }

        override fun onDraw(canvas: Canvas) {
            val u = width / 11f
            for (i in 0 until 3) canvas.drawRect(3 * u, (3 + 2 * i) * u, 8 * u, (4 + 2 * i) * u, paint)
        }
    }

    private class DiskButton(context: Context) : PixelButton(context) {
        init {
            contentDescription = "💾"
        }

        override fun onDraw(canvas: Canvas) {
            val u = width / (DISK.size + 8f)
            DISK.forEachIndexed { y, line ->
                line.forEachIndexed { x, c ->
                    if (c != '#') return@forEachIndexed
                    canvas.drawRect((x + 4) * u, (y + 4) * u, (x + 5) * u, (y + 5) * u, paint)
                }
            }
        }
    }

    companion object {
        private val DISK = listOf(
            "###########.",
            "#.#....#..##",
            "#.#....#...#",
            "#.#....#...#",
            "#.######...#",
            "#..........#",
            "#.########.#",
            "#.#......#.#",
            "#.#.####.#.#",
            "#.#......#.#",
            "#.#.####.#.#",
            "############",
        )
        private const val ON_MAP = 1
        private const val WITH_CURSOR = 2
        const val DOWN = 0
        const val MOVE = 1
        const val UP = 2
        const val MENU = 3
        const val FORGET = 4
        private const val BUTTON = 40f
        private const val EDGE_WAIT_MS = 160L

        /** The whole picture is 4:3, wider with the maps in 16:9; as big as fits. */
        fun pictureSize(w: Int, h: Int, baseWidth: Int): Pair<Int, Int> {
            val aspect = 4f / 3f * baseWidth / 256f
            val wanted = (w / aspect).toInt()
            return if (wanted > h) (h * aspect).toInt() to h else w to wanted
        }

        fun gamepadConnected(): Boolean = InputDevice.getDeviceIds().any { id ->
            val d = InputDevice.getDevice(id) ?: return@any false
            !d.isVirtual && (
                d.sources and InputDevice.SOURCE_GAMEPAD == InputDevice.SOURCE_GAMEPAD ||
                    d.sources and InputDevice.SOURCE_JOYSTICK == InputDevice.SOURCE_JOYSTICK
                )
        }
    }
}
