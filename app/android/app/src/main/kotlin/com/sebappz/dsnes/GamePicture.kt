package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.util.TypedValue
import android.view.Gravity
import android.view.InputDevice
import android.view.MotionEvent
import android.view.SurfaceView
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.widget.TextView

/**
 * The game's picture, played with a finger on it (cpp/touch_play.h), and its floating buttons:
 * on a map, the one that opens the game's own menu; where there is a cursor, an arrow at the
 * lower right that goes back. Held, either opens the pause menu. They go away while a gamepad
 * is being used and come back with a touch. The disk, at the upper left, is always there.
 * With the pad on the screen ([padShown]) there is a pause button instead of them, and the
 * picture is not played by touching it. Under the disk, the shortcut that changes from one way to the other.
 * Two of the game's own menus have buttons of ours, in a place they leave empty: see [Extra].
 */
@SuppressLint("ViewConstructor", "ClickableViewAccessibility")
class GamePicture(
    context: Context,
    /** What (see TouchEvent in dsnes_emu.cpp) and where, from 0 to 1 across the picture. */
    private val onTouch: (Int, Float, Float) -> Unit,
    /** The disk: save or load a state. */
    onSave: () -> Unit,
    onPause: () -> Unit,
    /** The shortcut: from touching to the pad on the screen, or back. */
    onMode: () -> Unit,
    private val label: (Extra) -> String,
    onExtra: (Extra) -> Unit,
    /** The buttons held in the pad on the screen, as bits. */
    onPad: (Int) -> Unit,
) : ViewGroup(context) {
    /** Buttons inside the game's menus: in which ([extraMenu]), where in its 256x224 pixels, and what presses them in a gamepad. */
    enum class Extra(val menu: Int, val left: Int, val top: Int, val right: Int, val bottom: Int, val select: Boolean = false) {
        EXIT(1, 128, 189, 234, 209),
        CONTROLS(2, 18, 50, 126, 72),
        MORE(2, 130, 50, 238, 72, select = true),
    }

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
    private val mode = ModeButton(context).apply {
        setOnClickListener { onMode() }
        setOnLongClickListener { onPause(); true }
        visibility = GONE
    }
    private val pad = ScreenPad(context, onPad).apply { visibility = GONE }
    private val pause = PauseButton(context).apply {
        setOnClickListener { onPause() }
        visibility = GONE
    }

    /** The game's buttons on the screen; they too go away while a gamepad is being used. */
    var padShown = false
        set(value) {
            if (value && !field) fingers = true
            field = value
            mode.on = value
            showButtons()
        }

    /** How much the shortcut shows, in percent; 0 takes it away. */
    var shortcutOpacity = 0
        set(value) {
            field = value
            mode.rest = value / 100f
            showButtons()
        }

    fun shapePad(size: PadSize, percent: Int) {
        if (pad.size != size) requestLayout()
        pad.size = size
        pad.alpha = percent / 100f
        pause.rest = percent / 100f
    }

    fun releasePad() = pad.release()

    private val extraButtons = Extra.entries.associateWith { extra ->
        TextView(context).apply {
            background = GameStyle.box(context)
            typeface = GameStyle.headingFont(context)
            setTextColor(GameStyle.TEXT)
            gravity = Gravity.CENTER
            maxLines = 1
            includeFontPadding = false
            setPadding(0, 0, 0, 0)
            setOnClickListener { onExtra(extra) }
            visibility = GONE
        }
    }

    /** The buttons inside the game's menus go with its windows. */
    fun colorExtra(colors: WindowColors) = extraButtons.values.forEach {
        it.background = if (colors.inside == WindowColors.Inside.ORIGINAL) GameStyle.box(context)
        else GameStyle.sample(context, colors.inside.rgb or OPAQUE, selected = false)
        it.setTextColor(if (colors.letters == WindowColors.Letters.ORIGINAL) GameStyle.TEXT else colors.letters.rgb or OPAQUE)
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

    /** The game's menu that is on screen, if it has buttons of ours; 0 for none. */
    var extraMenu = 0
        set(value) {
            if (field == value) return
            field = value
            showButtons()
        }

    /** What Start or Select press now. */
    fun extraFor(select: Boolean) = Extra.entries.firstOrNull { it.menu == extraMenu && it.select == select }

    /** In a small window over other apps nothing can be touched. */
    var floating = false
        set(value) {
            field = value
            showButtons()
        }

    private fun showButtons() {
        val begun = begun && !floating
        val withPad = begun && fingers && padShown
        if (!withPad) pad.release()
        pad.visibility = if (withPad) VISIBLE else GONE
        pause.visibility = pad.visibility
        button.visibility = if (begun && fingers && !padShown && place == ON_MAP) VISIBLE else GONE
        back.visibility = if (begun && fingers && !padShown && place == WITH_CURSOR) VISIBLE else GONE
        disk.visibility = if (begun && diskOpacity > 0) VISIBLE else GONE
        mode.visibility = if (begun && fingers && shortcutOpacity > 0) VISIBLE else GONE
        for ((extra, button) in extraButtons) {
            val on = begun && extra.menu == extraMenu
            button.visibility = if (on) VISIBLE else GONE
            if (!on) continue
            val text = if (fingers) label(extra) else "${if (extra.select) "Select" else "Start"}: ${label(extra)}"
            if (button.text.toString() == text) continue
            button.text = text
            requestLayout()
        }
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
            requestLayout()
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
        addView(pad)
        addView(button)
        addView(back)
        extraButtons.values.forEach(::addView)
        addView(disk)
        addView(mode)
        addView(pause)
    }

    /** The game has begun: before, there is nothing to open. */
    fun begin() {
        begun = true
        fingers = padShown || !gamepadConnected()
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
        mode.measure(side, side)
        pause.measure(side, side)
        pad.measure(MeasureSpec.makeMeasureSpec(measuredWidth, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(measuredHeight, MeasureSpec.EXACTLY))
        back.measure(MeasureSpec.makeMeasureSpec(dp(BackBox.WIDTH), MeasureSpec.EXACTLY), side)
        val shown = extraButtons.filterKeys { it.menu == extraMenu }
        // The letters are squares, eight pixels like the game's; smaller, and all the same, if some do not fit.
        val letter = shown.minOfOrNull { (it, button) -> (it.right - it.left) * w / baseWidth * .92f / button.text.length.coerceAtLeast(1) } ?: 0f
        for ((it, button) in shown) {
            button.setTextSize(TypedValue.COMPLEX_UNIT_PX, minOf(8f * h / 224, letter))
            button.measure(
                MeasureSpec.makeMeasureSpec((it.right - it.left) * w / baseWidth, MeasureSpec.EXACTLY),
                MeasureSpec.makeMeasureSpec((it.bottom - it.top) * h / 224, MeasureSpec.EXACTLY),
            )
        }
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        val w = r - l
        val h = b - t
        val x = (w - surface.measuredWidth) / 2
        val y = (h - surface.measuredHeight) / 2
        pad.layout(0, 0, w, h)
        surface.layout(x, y, x + surface.measuredWidth, y + surface.measuredHeight)
        for ((it, button) in extraButtons) {
            if (it.menu != extraMenu) continue
            val at = x + (it.left + (baseWidth - 256) / 2) * surface.measuredWidth / baseWidth
            val top = y + it.top * surface.measuredHeight / 224
            button.layout(at, top, at + button.measuredWidth, top + button.measuredHeight)
        }
        // Beside the picture if there is room, or on its corner.
        val side = button.measuredWidth
        val margin = dp(10f)
        val left = if (x >= side + 2 * margin) (x - side) / 2 else margin
        button.layout(left, h - margin - side, left + side, h - margin)
        disk.layout(left, margin, left + side, margin + side)
        // Under the disk, or beside it where the L button would be; in its place if there is none.
        val under = margin + side + dp(8f)
        val beside = diskOpacity > 0 && !PadLayout(w.toFloat(), h.toFloat(), pad.size.times).roomOverL((under + side).toFloat())
        val modeX = if (beside) left + side + dp(8f) else left
        val modeY = if (beside || diskOpacity == 0) margin else under
        mode.layout(modeX, modeY, modeX + side, modeY + side)
        pause.layout(w - left - side, margin, w - left, margin + side)
        val wide = back.measuredWidth
        val right = if (x >= wide + 2 * margin) w - (x - wide) / 2 else w - margin
        back.layout(right - wide, h - margin - side, right, h - margin)
    }

    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var downX = 0f
    private var downY = 0f
    private var moved = false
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
                if (padShown) return false
                if (x < surface.left || x >= surface.right || y < surface.top || y >= surface.bottom) return false
                downX = x
                downY = y
                waiting = true
                moved = false
                if (EdgeSwipe.starts(this, x)) postDelayed(sendDown, EDGE_WAIT_MS) else sendDown.run()
            }
            MotionEvent.ACTION_MOVE -> when {
                !waiting -> send(MOVE, x, y)
                Math.abs(x - downX) > maxOf(2 * slop.toFloat(), Math.abs(y - downY)) -> {  // not the swipe: it leads the character
                    removeCallbacks(sendDown)
                    sendDown.run()
                    send(MOVE, x, y)
                }
                !moved && Math.abs(x - downX) + Math.abs(y - downY) > slop -> {
                    moved = true
                    removeCallbacks(sendDown)
                    postDelayed(sendDown, SwipeTrack.LIMIT_MS)
                }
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
            drawLines(canvas, width.toFloat(), paint)
        }
    }

    /** Two bars. */
    private class PauseButton(context: Context) : PixelButton(context) {
        init {
            contentDescription = "❚❚"
        }

        override fun onDraw(canvas: Canvas) {
            val u = width / 11f
            for (x in listOf(3, 6)) canvas.drawRect(x * u, 3 * u, (x + 2) * u, 8 * u, paint)
        }
    }

    private class DiskButton(context: Context) : PixelButton(context) {
        init {
            contentDescription = "💾"
        }

        override fun onDraw(canvas: Canvas) {
            drawDisk(canvas, width.toFloat(), paint)
        }
    }

    /** A gamepad, in gold while there is one on the screen. */
    private class ModeButton(context: Context) : PixelButton(context) {
        var on = false
            set(value) {
                field = value
                paint.color = if (value) GameStyle.GOLD else GameStyle.TEXT
                invalidate()
            }

        init {
            contentDescription = "🎮"
        }

        override fun onDraw(canvas: Canvas) {
            drawGamepad(canvas, width.toFloat(), paint)
        }
    }

    companion object {
        private val GAMEPAD = listOf(
            "..#####......#####..",
            ".#.....######.....#.",
            "#..................#",
            "#...#..........#...#",
            "#..###........#.#..#",
            "#...#..##..##..#...#",
            "#..................#",
            ".#.....######.....#.",
            "..#####......#####..",
        )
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

        /** What is drawn on the buttons, [width] wide: the tutorial shows them too. */
        fun drawLines(canvas: Canvas, width: Float, paint: Paint) {
            val u = width / 11f
            for (i in 0 until 3) canvas.drawRect(3 * u, (3 + 2 * i) * u, 8 * u, (4 + 2 * i) * u, paint)
        }

        fun drawDisk(canvas: Canvas, width: Float, paint: Paint) = drawSquares(DISK, 20, canvas, width, paint)

        fun drawGamepad(canvas: Canvas, width: Float, paint: Paint) = drawSquares(GAMEPAD, 26, canvas, width, paint)

        /** In the middle of a button [across] squares wide. */
        private fun drawSquares(what: List<String>, across: Int, canvas: Canvas, width: Float, paint: Paint) {
            val u = width / across
            val left = (across - what[0].length) / 2f
            val top = (across - what.size) / 2f
            what.forEachIndexed { y, line ->
                line.forEachIndexed { x, c ->
                    if (c == '#') canvas.drawRect((x + left) * u, (y + top) * u, (x + left + 1) * u, (y + top + 1) * u, paint)
                }
            }
        }

        private const val OPAQUE = 0xFF000000.toInt()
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
