package com.sebappz.dsnes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.BitmapDrawable
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * A list over the game or the pause menu: up / down moves, A picks, B or the arrow goes back,
 * to the list from which it was opened if there was one.
 */
class MenuListPage(context: Context) : FrameLayout(context) {
    /** [checked] null: something to do, not a choice. [sample]: colours, inside and letters, that the row shows. [card]: a saved game to choose, in the place of the label. */
    class Item(val label: String, val checked: Boolean? = null, val picture: Bitmap? = null, val sample: Pair<Int, Int>? = null, val card: GameCard.What? = null)

    /** [about]: the saved game that it asks about, over the rows. */
    private class Page(val heading: String, val hint: () -> String, val source: () -> List<Item>, val pick: (Int) -> Unit, val about: GameCard.What?, var index: Int = 0)

    /** The lists behind this one. */
    private val behind = ArrayDeque<Page>()
    private var page = Page("", { "" }, { emptyList() }, {}, null)

    /** The last list was closed with the arrow or B, not by what was picked. */
    var onLeave: () -> Unit = {}

    /** Of the page on sight; null when there is none. */
    val heading: String? get() = if (isOpen) page.heading else null

    private val title = text(14f, TEXT, GameStyle.headingFont(context))
    private val note = text(14f, MUTED)
    private val list = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private val rows = mutableListOf<View>()
    private var index = 0
    private var before = 0
    private var emptying = false
    private val frame = FrameLayout(context)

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
        // Only as tall as it needs; the arrow stays in its corner while the rows scroll.
        addView(frame.apply {
            addView(card, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(BackBox(context) { close() }, LayoutParams(dp(BackBox.WIDTH), dp(BackBox.HEIGHT), Gravity.BOTTOM or Gravity.END).apply {
                marginEnd = dp(20f)
                bottomMargin = dp(20f)
            })
        }, LayoutParams(width(NARROW), ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER).apply {
            topMargin = dp(16f)
            bottomMargin = dp(16f)
        })
    }

    private fun width(most: Float) = minOf(dp(most), resources.displayMetrics.widthPixels - dp(16f))
    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()
    private fun text(size: Float, color: Int, font: Typeface = GameStyle.font(context)) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        typeface = font
    }

    fun open(heading: String, hint: String, source: () -> List<Item>, pick: (Int) -> Unit) = open(heading, { hint }, source, null, pick)

    fun open(heading: String, hint: () -> String, source: () -> List<Item>, about: GameCard.What? = null, pick: (Int) -> Unit) {
        if (isOpen) behind.addLast(page.also { it.index = index })
        show(Page(heading, hint, source, pick, about))
    }

    private fun show(new: Page) {
        page = new
        title.text = new.heading
        rows.clear()
        // A finger on one of them is told that it goes: that must not bring the rows back in the middle.
        emptying = true
        list.removeAllViews()
        emptying = false
        index = new.index
        val items = new.source()
        // Two saved games to choose from go side by side where they fit.
        val pair = items.size == 2 && items.all { it.card != null } && width(WIDE) >= dp(560f)
        frame.layoutParams = frame.layoutParams.also { it.width = width(if (pair) WIDE else NARROW) }
        new.about?.let {
            list.addView(GameCard(context, it), LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(10f) })
        }
        val side = if (pair) LinearLayout(context).also { list.addView(it) } else null
        items.forEachIndexed { i, item ->
            val row = item.card?.let { GameCard(context, it) } ?: row(item)
            row.setOnClickListener { index = i; activate() }
            row.lightAtOnce({ before = index; index = i; refresh() }) { if (!emptying) { index = before; refresh() } }
            rows += row
            if (side != null) {
                side.addView(row, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f).apply { if (i > 0) marginStart = dp(12f) })
            } else {
                list.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                    if (item.card != null) bottomMargin = dp(8f)
                })
            }
        }
        refresh()
        visibility = VISIBLE
    }

    private fun row(item: Item) = text(17f, TEXT).apply {
        setPadding(dp(18f), dp(8f), dp(18f), dp(8f))
        item.picture?.let {
            gravity = Gravity.CENTER_VERTICAL
            compoundDrawablePadding = dp(14f)
            setCompoundDrawables(BitmapDrawable(resources, it).apply { setBounds(0, 0, dp(80f), dp(60f)) }, null, null, null)
        }
    }

    /** What the rows say has changed. */
    fun update() {
        if (isOpen) refresh()
    }

    /** Goes back. Returns true when it was open. */
    fun close(): Boolean {
        if (!isOpen) return false
        behind.removeLastOrNull()?.let { show(it); return true }
        visibility = GONE
        onLeave()
        return true
    }

    fun closeAll() {
        behind.clear()
        visibility = GONE
    }

    fun move(delta: Int) {
        if (rows.isEmpty()) return
        index = (index + delta + rows.size) % rows.size
        refresh()
        rows[index].let { it.requestRectangleOnScreen(Rect(0, 0, it.width, it.height)) }
    }

    fun activate() {
        if (index !in rows.indices) return
        page.pick(index)
        refresh()
    }

    private fun refresh() {
        note.text = page.hint()
        note.visibility = if (note.text.isEmpty()) GONE else VISIBLE
        val items = page.source()
        if (items.size == rows.size) return items.forEachIndexed(::refresh)
        page.index = index
        show(page)  // a choice that brings others with it, or takes them away
    }

    private fun refresh(i: Int, item: Item) {
        val row = rows.getOrNull(i) ?: return
        if (row is GameCard) return row.chosen(i == index)
        if (row !is TextView) return
        row.text = when (item.checked) {
            null -> item.label
            true -> "●  ${item.label}"
            false -> "○  ${item.label}"
        }
        item.sample?.let { (inside, letters) ->
            row.background = GameStyle.sample(context, inside or OPAQUE, i == index)
            row.setTextColor(letters or OPAQUE)
            return
        }
        row.background = if (i == index) GameStyle.row(context) else null
        row.setTextColor(if (item.checked == true || (i == index && item.checked == null)) GameStyle.GOLD else if (i == index) Color.WHITE else TEXT)
    }

    private companion object {
        const val NARROW = 480f
        const val WIDE = 760f
        const val TEXT = GameStyle.TEXT
        const val MUTED = GameStyle.MUTED
        const val OPAQUE = 0xFF000000.toInt()
    }
}
