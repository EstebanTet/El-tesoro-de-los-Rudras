package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Rect
import android.os.Build
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout

/** How far from the right side the swipe that changes the screens may start, in dp. */
enum class SwipeZone(val key: String, val fallback: String, val dp: Float) {
    NARROW("emu_swipe_narrow", "Narrow", 56f),
    NORMAL("emu_swipe_normal", "Normal", 110f),
    WIDE("emu_swipe_wide", "Wide", 170f),
}

/**
 * What belongs to this device and not to who plays: it goes neither in the copies nor in the cloud, and Android's
 * own copy leaves it out too (res/xml/backup_rules.xml and data_extraction_rules.xml).
 */
class DeviceOptions(context: Context) {
    private val prefs = context.getSharedPreferences("device", Context.MODE_PRIVATE)

    /** With two screens, the swipe makes them change places. */
    var swipeSwaps: Boolean
        get() = prefs.getBoolean(SWIPE_SWAPS, true)
        set(on) = prefs.edit().putBoolean(SWIPE_SWAPS, on).apply()

    /** The game's buttons on the screen, which are of a size for each one. */
    var screenPad: Boolean
        get() = prefs.getBoolean(SCREEN_PAD, false)
        set(on) = prefs.edit().putBoolean(SCREEN_PAD, on).apply()

    var padSize: PadSize
        get() = prefs.getString(PAD_SIZE, null).let { name -> PadSize.entries.firstOrNull { it.name == name } } ?: PadSize.NORMAL
        set(size) = prefs.edit().putString(PAD_SIZE, size.name).apply()

    var padOpacity: Int
        get() = prefs.getInt(PAD_OPACITY, 75)
        set(percent) = prefs.edit().putInt(PAD_OPACITY, percent).apply()

    /** A button on the picture that changes between touching it and the pad. */
    var padShortcut: Boolean
        get() = prefs.getBoolean(PAD_SHORTCUT, true)
        set(on) = prefs.edit().putBoolean(PAD_SHORTCUT, on).apply()

    var shortcutOpacity: Int
        get() = prefs.getInt(SHORTCUT_OPACITY, 35)
        set(percent) = prefs.edit().putInt(SHORTCUT_OPACITY, percent).apply()

    private companion object {
        const val PAD_SHORTCUT = "padShortcut"
        const val SHORTCUT_OPACITY = "shortcutOpacity"
        const val SCREEN_PAD = "screenPad"
        const val PAD_SIZE = "padSize"
        const val PAD_OPACITY = "padOpacity"
        const val SWIPE_SWAPS = "swipeSwaps"
    }
}

/** Whether a finger makes the swipe. Distances in dp, times in ms. */
class SwipeTrack {
    private var x = 0f
    private var y = 0f
    private var time = 0L
    private var length = 0f
    private var hurry = false
    private var possible = false
    private var onlyDown = false

    /** [fromRight]: how far from the right side it starts. [onPanel]: over lists, that also move with a finger; from its
     *  tabs, that do not, it may be drawn down anywhere. */
    fun down(x: Float, y: Float, time: Long, fromRight: Float, width: Float, zone: SwipeZone, onPanel: Boolean) {
        this.x = x
        this.y = y
        this.time = time
        length = if (onPanel) ON_PANEL else LENGTH
        val beside = fromRight < reach(width, zone, onPanel)
        onlyDown = onPanel && !beside
        possible = beside || (onPanel && y < TABS)
        hurry = !onlyDown && fromRight >= SwipeZone.NARROW.dp
    }

    fun cancel() {
        possible = false
    }

    /** True or false once, when it has gone up or down; null while it has not. */
    fun move(x: Float, y: Float, time: Long): Boolean? {
        if (!possible) return null
        val dx = Math.abs(x - this.x)
        val dy = Math.abs(y - this.y)
        // Far from the edge, a finger that goes slowly is leading the character.
        if ((hurry && time - this.time > LIMIT_MS) || (dx > length && dx > dy)) {
            possible = false
            return null
        }
        if (dy < length || dx > dy) return null
        possible = false
        return (y < this.y).takeUnless { it && onlyDown }
    }

    companion object {
        const val LIMIT_MS = 700L
        private const val LENGTH = 40f
        private const val ON_PANEL = 48f
        private const val TABS = 90f

        /** Never more than a third of the screen. */
        fun reach(width: Float, zone: SwipeZone, onPanel: Boolean): Float =
            minOf(if (onPanel) maxOf(zone.dp * .75f, SwipeZone.NARROW.dp) else zone.dp, width / 3)
    }
}

/** A finger that goes up or down along the right side of a screen. [onPanel]: whether the panel is at that height. */
class EdgeSwipe(private val view: View, private val onPanel: (y: Float) -> Boolean, private val onSwipe: (up: Boolean) -> Boolean) {
    private val track = SwipeTrack()

    /** Follows [event]; true when the swipe has been made and used. */
    fun follow(event: MotionEvent): Boolean {
        val dp = view.resources.displayMetrics.density
        val x = event.x / dp
        val y = event.y / dp
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN ->
                track.down(x, y, event.eventTime, view.width / dp - x, view.width / dp, zone, onPanel(event.y))
            MotionEvent.ACTION_POINTER_DOWN -> track.cancel()
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP ->
                return track.move(x, y, event.eventTime)?.let(onSwipe) == true
        }
        return false
    }

    companion object {
        /** The one chosen in the options. */
        var zone = SwipeZone.NORMAL

        /** Off, no finger may be going to swipe. */
        var on = true

        /** Whether a finger at [x] on the game may be going to swipe. */
        fun starts(view: View, x: Float): Boolean {
            val dp = view.resources.displayMetrics.density
            return on && (view.width - x) / dp < SwipeTrack.reach(view.width / dp, zone, false)
        }

        /** The phone's own gesture of going back stays away from the right side of [view]. The left one keeps it. */
        fun reserve(view: View, on: Boolean) {
            if (Build.VERSION.SDK_INT < 29) return
            val strip = (SwipeZone.NARROW.dp * view.resources.displayMetrics.density).toInt()
            view.systemGestureExclusionRects = if (on) listOf(Rect(view.width - strip, 0, view.width, view.height)) else emptyList()
        }
    }
}

/** The content of the lower window: what is in it changes with [EdgeSwipe]. */
@SuppressLint("ViewConstructor")
class SwipeFrame(context: Context) : FrameLayout(context) {
    var onSwipe: ((Boolean) -> Boolean)? = null

    /** The game is here, in place of the panel. */
    var hasGame = false

    init {
        setBackgroundColor(GameStyle.NIGHT)  // beside the game's picture
    }

    private val swipe = EdgeSwipe(this, { !hasGame }) { up -> onSwipe?.invoke(up) == true }

    override fun onInterceptTouchEvent(ev: MotionEvent) = swipe.follow(ev)

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        swipe.follow(event)
        return true
    }
}
