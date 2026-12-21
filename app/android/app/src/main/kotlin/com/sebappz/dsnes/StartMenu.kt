package com.sebappz.dsnes

import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

/**
 * First screen of Rudra no Hihou: a row of options over the game's own title picture and
 * music, which the emulator makes from the player's ROM (cpp/rudra_stage.h). The app has
 * neither of them inside.
 */
class StartMenu(
    context: Context,
    private val options: List<Pair<String, () -> Unit>>,
    heading: String,
    /** One screen held upright: the options go in rows over the picture. */
    private val upright: Boolean = false,
) : FrameLayout(context) {
    /** Rows (top, bottom) the title may use; null = the whole height. */
    var area: Pair<Int, Int>? = null
    private val content = FrameLayout(context)
    val page = MenuListPage(context)
    private val buttons = mutableListOf<TextView>()
    private var index = 0

    /** Shown until the title picture is ready, only the first time. */
    private val waiting = TextView(context).apply {
        setTextColor(MUTED)
        textSize = 15f
        gravity = Gravity.CENTER
        visibility = GONE
    }
    private val name = TextView(context).apply {
        text = heading
        setTextColor(Color.WHITE)
        textSize = 34f
        typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
        gravity = Gravity.CENTER
        visibility = GONE
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    init {
        val middle = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            addView(name)
            addView(waiting)
        }
        content.addView(middle, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        // Upright (a phone) the options do not fit side by side.
        val rows = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
        }
        val line = List(if (upright) 2 else 1) {
            LinearLayout(context).apply { gravity = Gravity.CENTER }.also(rows::addView)
        }
        options.forEachIndexed { i, (label, _) ->
            val button = TextView(context).apply {
                text = label
                textSize = if (upright) 14f else 17f
                maxLines = 1
                typeface = Typeface.DEFAULT_BOLD
                setPadding(dp(16f), dp(8f), dp(16f), dp(8f))
                setOnClickListener { index = i; activate() }
            }
            buttons += button
            line[if (upright && i >= FIRST_ROW) 1 else 0].addView(button, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                marginStart = dp(4f)
                marginEnd = dp(4f)
                topMargin = dp(4f)
            })
        }
        content.addView(rows, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = dp(12f)
        })
        addView(content, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        addView(page, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        refresh()
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
        val (top, bottom) = area ?: return
        content.measure(
            MeasureSpec.makeMeasureSpec(measuredWidth, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(bottom - top, MeasureSpec.EXACTLY),
        )
    }

    override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
        super.onLayout(changed, l, t, r, b)
        val (top, bottom) = area ?: return
        content.layout(0, top, r - l, bottom)
    }

    /** [message] while the title picture is made; null once it is on screen. */
    fun showWaiting(message: String?) {
        val shown = if (message == null) GONE else VISIBLE
        waiting.text = message
        waiting.visibility = shown
        name.visibility = shown
    }

    fun move(delta: Int) {
        if (page.isOpen) return page.move(delta)
        index = (index + delta + buttons.size) % buttons.size
        refresh()
    }

    fun activate() {
        if (page.isOpen) return page.activate()
        refresh()
        options[index].second()
    }

    private fun refresh() = buttons.forEachIndexed { i, b ->
        b.setTextColor(if (i == index) Color.WHITE else MUTED)
        b.background = GradientDrawable().apply {
            cornerRadius = dp(100f).toFloat()
            setColor(if (i == index) RED else SHADE)
        }
    }

    private companion object {
        /** Options on the first row when upright. */
        const val FIRST_ROW = 3
        const val RED = 0xFFB3122E.toInt()
        const val SHADE = 0xB3101014.toInt()
        const val MUTED = 0xFFC9C6D1.toInt()
    }
}
