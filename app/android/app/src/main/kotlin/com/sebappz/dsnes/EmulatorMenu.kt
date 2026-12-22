package com.sebappz.dsnes

import android.content.Context
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.SpannableString
import android.text.Spanned
import android.text.style.RelativeSizeSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Pause menu of the in-app emulator, opened with L2: continue, speed, the port's options,
 * the guide, restart, back to the first page and close the game. Whatever
 * needs a list or a question opens it in [page].
 *
 * [move] / [activate] are called by [EmulatorActivity] for gamepads. Texts come translated
 * from Dart ([texts], keys `emu_menu_*`), with English fallbacks. Colors are in [GameStyle].
 */
class EmulatorMenu(
    context: Context,
    private val texts: Bundle?,
    private val hidden: Set<Action> = emptySet(),
    /** Saving and loading are on the disk button: here only when the player has taken it away. */
    private val disk: () -> Boolean = { true },
    private val speedLabel: () -> String = { "X1" },
    private val onAction: (Action) -> Unit,
) : FrameLayout(context) {

    enum class Action { RESUME, SAVE, LOAD, SPEED, OPTIONS, GUIDE, RESET, EXIT, QUIT }

    companion object {
        private const val TEXT = GameStyle.TEXT
        private const val MUTED = GameStyle.MUTED
        private val ON_DISK = setOf(Action.SAVE, Action.LOAD)
        private val DOTS = intArrayOf(0xFF4C7EE8.toInt(), 0xFFE5484D.toInt(), 0xFF3DBA6A.toInt(), 0xFFF5C02E.toInt())
    }

    private val actions = Action.entries.filter { it !in hidden }
    private var index = 0
    private var before = 0

    private val rows = mutableListOf<TextView>()
    /** Lists and questions, over the menu. */
    val page = MenuListPage(context)

    private fun t(key: String, fallback: String) = texts?.getString(key)?.takeIf { it.isNotBlank() } ?: fallback
    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)

    init {
        setBackgroundColor(GameStyle.BACKDROP)
        isClickable = true
        visibility = GONE

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GameStyle.window(context)
            val p = dp(24f).toInt()
            setPadding(p, p, p, p)
        }

        // Title with the four button-color dots.
        val title = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        DOTS.forEach { c ->
            title.addView(android.view.View(context).apply {
                background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(c) }
            }, LinearLayout.LayoutParams(dp(9f).toInt(), dp(9f).toInt()).apply { marginEnd = dp(4f).toInt() })
        }
        title.addView(TextView(context).apply {
            typeface = GameStyle.headingFont(context)
            text = t("emu_menu_title", "Paused")
            setTextColor(TEXT)
            textSize = 14f
            setPadding(dp(10f).toInt(), 0, 0, 0)
        })
        card.addView(title)

        val labels = mapOf(
            Action.RESUME to t("emu_menu_resume", "Continue"),
            Action.SAVE to t("emu_menu_save", "Save state"),
            Action.LOAD to t("emu_menu_load", "Load state"),
            Action.SPEED to "",  // written by refresh
            Action.OPTIONS to t("emu_menu_options", "Options"),
            Action.GUIDE to t("emu_menu_guide", "See the guide\n(in English, opens in the browser)"),
            Action.RESET to t("emu_menu_reset", "Restart game"),
            Action.EXIT to t("emu_menu_exit", "Back to start"),
            Action.QUIT to t("emu_menu_quit", "Close the game"),
        )
        actions.forEach { a ->
            val row = TextView(context).apply {
                typeface = GameStyle.headingFont(context)
                text = labels[a]?.let(::withNote)
                setLineSpacing(0f, 1.3f)
                textSize = 12f
                val h = dp(18f).toInt()
                val v = dp(8f).toInt()
                setPadding(h, v, h, v)
                setOnClickListener { index = actions.indexOf(a); activate() }
                lightAtOnce({ before = index; index = actions.indexOf(a); refresh() }) { index = before; refresh() }
            }
            rows += row
            card.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(4f).toInt()
            })
        }

        card.addView(TextView(context).apply {
            typeface = GameStyle.font(context)
            text = t("emu_menu_hint", "A select  ·  B / L2 back")
            setTextColor(MUTED)
            textSize = 13f
            gravity = Gravity.CENTER
            val side = dp(BackBox.WIDTH).toInt()  // clear of the arrow
            setPadding(side, dp(14f).toInt(), side, 0)
        })

        // Scrolls on a screen too low for every row, such as a phone on its side.
        val scroll = ScrollView(context).apply {
            isVerticalScrollBarEnabled = false
            addView(card)
        }
        // The arrow stays in its corner while the rows scroll.
        addView(FrameLayout(context).apply {
            addView(scroll, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
            addView(BackBox(context) { onAction(Action.RESUME) }, LayoutParams(dp(BackBox.WIDTH).toInt(), dp(BackBox.HEIGHT).toInt(), Gravity.BOTTOM or Gravity.END).apply {
                marginEnd = dp(20f).toInt()
                bottomMargin = dp(20f).toInt()
            })
        }, LayoutParams(minOf(dp(420f).toInt(), resources.displayMetrics.widthPixels), ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        addView(page, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    /** What comes after the first line, smaller. */
    private fun withNote(label: String): CharSequence {
        val end = label.indexOf('\n')
        if (end < 0) return label
        return SpannableString(label).apply { setSpan(RelativeSizeSpan(.7f), end, label.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE) }
    }

    val isOpen get() = visibility == VISIBLE

    fun open() {
        page.closeAll()
        rows.forEachIndexed { i, row -> row.visibility = if (disk() && actions[i] in ON_DISK) GONE else VISIBLE }
        index = 0
        refresh()
        visibility = VISIBLE
        showSelected()
    }

    fun close() {
        visibility = GONE
    }

    fun move(delta: Int) {
        if (page.isOpen) return page.move(delta)
        do index = (index + delta + actions.size) % actions.size while (rows[index].visibility == GONE)
        refresh()
        showSelected()
    }

    private fun showSelected() {
        val row = rows[index]
        // Once laid out: the menu may have just become visible.
        post {
            // The ends bring the title and the hint with them.
            val card = row.parent as ViewGroup
            when (index) {
                0 -> card.requestRectangleOnScreen(Rect(0, 0, card.width, row.bottom))
                rows.lastIndex -> card.requestRectangleOnScreen(Rect(0, row.top, card.width, card.height))
                else -> row.requestRectangleOnScreen(Rect(0, 0, row.width, row.height))
            }
        }
    }

    fun activate() {
        if (page.isOpen) return page.activate()
        onAction(actions[index])
    }

    fun refresh() {
        rows.forEachIndexed { i, row ->
            if (actions[i] == Action.SPEED) row.text = "${t("emu_menu_speed", "Speed")}: ${speedLabel()}"
            val selected = i == index
            row.background = if (selected) GameStyle.row(context) else null
            row.setTextColor(if (selected) GameStyle.GOLD else TEXT)
        }
    }
}
