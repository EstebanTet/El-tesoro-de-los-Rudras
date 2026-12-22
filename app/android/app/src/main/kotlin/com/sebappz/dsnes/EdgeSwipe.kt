package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout

/** A finger that goes up or down along the right side of a screen. */
class EdgeSwipe(private val view: View, private val onSwipe: (up: Boolean) -> Boolean) {
    private var x = 0f
    private var y = 0f
    private var possible = false

    /** Follows [event]; true when the swipe has been made and used. */
    fun follow(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                x = event.x
                y = event.y
                possible = starts(view, x)
            }
            MotionEvent.ACTION_POINTER_DOWN -> possible = false
            MotionEvent.ACTION_MOVE, MotionEvent.ACTION_UP -> if (possible) {
                val dx = Math.abs(event.x - x)
                val dy = Math.abs(event.y - y)
                if (dy > LENGTH * view.resources.displayMetrics.density) {
                    possible = false
                    if (dx < dy * .6f) return onSwipe(event.y < y)
                }
            }
        }
        return false
    }

    companion object {
        private const val LENGTH = 64f
        private const val WIDTH = 56f

        fun starts(view: View, x: Float) = x > view.width - WIDTH * view.resources.displayMetrics.density
    }
}

/** The content of the lower window: what is in it changes with [EdgeSwipe]. */
@SuppressLint("ViewConstructor")
class SwipeFrame(context: Context) : FrameLayout(context) {
    var onSwipe: ((Boolean) -> Boolean)? = null

    init {
        setBackgroundColor(GameStyle.NIGHT)  // beside the game's picture
    }

    private val swipe = EdgeSwipe(this) { up -> onSwipe?.invoke(up) == true }

    override fun onInterceptTouchEvent(ev: MotionEvent) = swipe.follow(ev)

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        swipe.follow(event)
        return true
    }
}
