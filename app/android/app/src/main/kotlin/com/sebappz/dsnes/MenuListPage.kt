package com.sebappz.dsnes

import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** A list over the pause menu (cheats, languages): up / down moves, A picks, B or the arrow goes back. */
class MenuListPage(context: Context) : FrameLayout(context) {
    /** [checked] null: something to do, not a choice. */
    class Item(val label: String, val checked: Boolean?)

    private val title = text(14f, TEXT, GameStyle.headingFont(context))
    private val note = text(14f, MUTED)
    private val list = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private val rows = mutableListOf<TextView>()
    private var items: () -> List<Item> = { emptyList() }
    private var onPick: (Int) -> Unit = {}
    private var index = 0
    private var before = 0

    val isOpen get() = visibility == VISIBLE

    init {
        setBackgroundColor(GameStyle.BACKDROP)
        isClickable = true
        visibility = GONE
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GameStyle.window(context)
            val p = dp(24f)
            setPadding(p, p, p, p)
            addView(title)
            addView(note)
            addView(ScrollView(context).apply {
                // The last ones can be scrolled clear of the arrow.
                clipToPadding = false
                setPadding(0, 0, 0, dp(BackBox.HEIGHT))
                addView(list)
            }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f).apply { topMargin = dp(12f) })
        }
        addView(card, LayoutParams(dp(480f), ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER).apply {
            topMargin = dp(16f)
            bottomMargin = dp(16f)
        })
        addView(FrameLayout(context).apply {
            addView(BackBox(context) { close() }, LayoutParams(dp(BackBox.WIDTH), dp(BackBox.HEIGHT), Gravity.BOTTOM or Gravity.END))
        }, LayoutParams(dp(480f - 40f), ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER).apply {
            topMargin = dp(16f)
            bottomMargin = dp(16f + 20f)
        })
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()
    private fun text(size: Float, color: Int, font: Typeface = GameStyle.font(context)) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        typeface = font
    }

    fun open(heading: String, hint: String, source: () -> List<Item>, pick: (Int) -> Unit) {
        title.text = heading
        note.text = hint
        items = source
        onPick = pick
        index = 0
        rows.clear()
        list.removeAllViews()
        source().forEachIndexed { i, _ ->
            val row = text(17f, TEXT).apply {
                setPadding(dp(18f), dp(8f), dp(18f), dp(8f))
                setOnClickListener { index = i; activate() }
                lightAtOnce({ before = index; index = i; refresh() }) { index = before; refresh() }
            }
            rows += row
            list.addView(row)
        }
        refresh()
        visibility = VISIBLE
    }

    /** Returns true when it was open. */
    fun close(): Boolean {
        if (!isOpen) return false
        visibility = GONE
        return true
    }

    fun move(delta: Int) {
        if (rows.isEmpty()) return
        index = (index + delta + rows.size) % rows.size
        refresh()
        rows[index].let { it.requestRectangleOnScreen(Rect(0, 0, it.width, it.height)) }
    }

    fun activate() {
        if (index !in rows.indices) return
        onPick(index)
        refresh()
    }

    private fun refresh() = items().forEachIndexed { i, item ->
        val row = rows.getOrNull(i) ?: return@forEachIndexed
        row.text = when (item.checked) {
            null -> item.label
            true -> "●  ${item.label}"
            false -> "○  ${item.label}"
        }
        row.background = if (i == index) GameStyle.row(context) else null
        row.setTextColor(if (item.checked == true || (i == index && item.checked == null)) GameStyle.GOLD else if (i == index) Color.WHITE else TEXT)
    }

    private companion object {
        const val TEXT = GameStyle.TEXT
        const val MUTED = GameStyle.MUTED
    }
}
