package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View
import android.widget.TextView

/** The small box with an arrow to the left, at the lower right of a menu: back. */
class BackBox(context: Context, onBack: () -> Unit) : View(context) {
    private val paint = Paint().apply { color = GameStyle.TEXT }

    /** How opaque it is while nobody touches it. */
    var rest = 1f
        set(value) {
            field = value
            alpha = value
        }

    init {
        background = GameStyle.box(context)
        contentDescription = "←"
        setOnClickListener { onBack() }
    }

    override fun setPressed(pressed: Boolean) {
        super.setPressed(pressed)
        alpha = if (pressed) 1f else rest
        background = GameStyle.box(context, selected = pressed)
        paint.color = if (pressed) GameStyle.GOLD else GameStyle.TEXT
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        // In squares, like the letters.
        val p = (height / 14f).toInt().coerceAtLeast(1).toFloat()
        val left = width / 2f - 5 * p
        val middle = height / 2f
        for (i in 0 until 4) canvas.drawRect(left + i * p, middle - (i + .5f) * p, left + (i + 1) * p, middle + (i + .5f) * p, paint)
        canvas.drawRect(left + 4 * p, middle - p, left + 10 * p, middle + p, paint)
    }

    companion object {
        const val WIDTH = 52f
        const val HEIGHT = 38f
    }
}

/** [down] as soon as a finger touches it, in gold; [undo] when it turns out to be something else, a scroll. */
@SuppressLint("ClickableViewAccessibility")
fun View.lightAtOnce(down: () -> Unit, undo: () -> Unit) = setOnTouchListener { _, e ->
    when (e.actionMasked) {
        MotionEvent.ACTION_DOWN -> {
            down()
            (this as? TextView)?.setTextColor(GameStyle.GOLD)
        }
        MotionEvent.ACTION_CANCEL -> undo()
    }
    false
}
