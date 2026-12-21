package com.sebappz.dsnes

import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** A list over the pause menu (cheats, languages): up / down moves, A picks, B goes back. */
class MenuListPage(context: Context) : FrameLayout(context) {
    class Item(val label: String, val checked: Boolean)

    private val title = text(22f, TEXT, bold = true)
    private val note = text(14f, MUTED)
    private val list = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private val rows = mutableListOf<TextView>()
    private var items: () -> List<Item> = { emptyList() }
    private var onPick: (Int) -> Unit = {}
    private var index = 0

    val isOpen get() = visibility == VISIBLE

    init {
        setBackgroundColor(BACKDROP)
        isClickable = true
        visibility = GONE
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(SURFACE, 20f)
            val p = dp(24f)
            setPadding(p, p, p, p)
            addView(title)
            addView(note)
            addView(ScrollView(context).apply { addView(list) }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f).apply { topMargin = dp(12f) })
        }
        addView(card, LayoutParams(dp(480f), ViewGroup.LayoutParams.MATCH_PARENT, Gravity.CENTER).apply {
            topMargin = dp(16f)
            bottomMargin = dp(16f)
        })
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()
    private fun rounded(color: Int, radius: Float) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }
    private fun text(size: Float, color: Int, bold: Boolean = false) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        if (bold) typeface = Typeface.DEFAULT_BOLD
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
            val row = text(17f, TEXT, bold = true).apply {
                setPadding(dp(18f), dp(8f), dp(18f), dp(8f))
                setOnClickListener { index = i; activate() }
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
        row.text = "${if (item.checked) "●" else "○"}  ${item.label}"
        row.background = if (i == index) rounded(PURPLE, 100f) else null
        row.setTextColor(if (i == index) Color.WHITE else if (item.checked) LAVENDER else TEXT)
    }

    private companion object {
        const val BACKDROP = 0xE6000000.toInt()
        const val SURFACE = 0xFF221F27.toInt()
        const val PURPLE = 0xFF6C5FD3.toInt()
        const val LAVENDER = 0xFFB2ABE8.toInt()
        const val TEXT = 0xFFF1F0F5.toInt()
        const val MUTED = 0xFF9D99A8.toInt()
    }
}
