package com.sebappz.dsnes

import android.content.Context
import android.graphics.Color
import android.graphics.Rect
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.io.File
import java.text.DateFormat
import java.util.Date

/**
 * Pause menu of the in-app emulator, opened with L2: continue, save state,
 * load state (4 slots, picked with left / right), restart the game, exit to
 * the library and quit DSnes, which asks first.
 *
 * Gamepad only: [move] / [changeSlot] / [activate] are called by
 * [EmulatorActivity]. Texts come translated from Dart ([texts], keys
 * `emu_menu_*`), with English fallbacks. Colors follow the app theme
 * (lib/ui/app_theme.dart).
 */
class EmulatorMenu(
    context: Context,
    private val texts: Bundle?,
    private val stateFile: (slot: Int) -> File,
    private val hidden: Set<Action> = emptySet(),
    private val speedLabel: () -> String = { "X1" },
    private val onAction: (Action, slot: Int) -> Unit,
) : FrameLayout(context) {

    enum class Action { RESUME, SAVE, LOAD, SPEED, PICTURE, CHEATS, LANGUAGE, RESET, EXIT, QUIT }

    companion object {
        const val SLOTS = 4
        private const val CANCEL = 0
        private const val QUIT = 1
        private const val BG = 0xCC000000.toInt()
        private const val SURFACE = 0xFF221F27.toInt()
        private const val EDGE = 0xFF3F3B48.toInt()
        private const val PURPLE = 0xFF6C5FD3.toInt()
        private const val LAVENDER = 0xFFB2ABE8.toInt()
        private const val TEXT = 0xFFF1F0F5.toInt()
        private const val MUTED = 0xFF9D99A8.toInt()
        private val DOTS = intArrayOf(0xFF4C7EE8.toInt(), 0xFFE5484D.toInt(), 0xFF3DBA6A.toInt(), 0xFFF5C02E.toInt())
    }

    private val actions = Action.entries.filter { it !in hidden }
    private var index = 0
    var slot = 0
        private set

    private val rows = mutableListOf<TextView>()
    private val confirm: FrameLayout
    private val confirmButtons = mutableListOf<TextView>()
    private var confirmIndex = CANCEL
    /** Cheats or languages, over the menu. */
    val page = MenuListPage(context)
    private val slotLabel: TextView
    private val slotInfo: TextView

    private fun t(key: String, fallback: String) = texts?.getString(key)?.takeIf { it.isNotBlank() } ?: fallback
    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)
    private fun rounded(color: Int, radius: Float, stroke: Int? = null) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius)
        stroke?.let { setStroke(dp(1f).toInt(), it) }
    }

    init {
        setBackgroundColor(BG)
        isClickable = true
        visibility = GONE

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(SURFACE, 20f, EDGE)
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
            text = t("emu_menu_title", "Paused")
            setTextColor(TEXT)
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            setPadding(dp(10f).toInt(), 0, 0, 0)
        })
        card.addView(title)

        // Slot picker.
        val slotBox = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(0xFF2D2A34.toInt(), 14f)
            val p = dp(14f).toInt()
            setPadding(p, p / 2, p, p / 2)
        }
        slotLabel = TextView(context).apply {
            setTextColor(LAVENDER)
            textSize = 18f
            typeface = Typeface.DEFAULT_BOLD
        }
        slotInfo = TextView(context).apply {
            setTextColor(MUTED)
            textSize = 14f
        }
        slotBox.addView(slotLabel)
        slotBox.addView(slotInfo)
        // Touch: a tap moves to the next slot.
        slotBox.setOnClickListener { changeSlot(1) }
        card.addView(slotBox, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
            topMargin = dp(16f).toInt()
            bottomMargin = dp(8f).toInt()
        })

        val labels = mapOf(
            Action.RESUME to t("emu_menu_resume", "Continue"),
            Action.SAVE to t("emu_menu_save", "Save state"),
            Action.LOAD to t("emu_menu_load", "Load state"),
            Action.SPEED to "",  // written by refresh
            Action.PICTURE to t("emu_menu_picture", "Picture"),
            Action.CHEATS to t("emu_menu_cheats", "Cheats"),
            Action.LANGUAGE to t("emu_menu_language", "Language"),
            Action.RESET to t("emu_menu_reset", "Restart game"),
            Action.EXIT to t("emu_menu_exit", "Exit to library"),
            Action.QUIT to t("emu_menu_quit", "Quit DSnes"),
        )
        actions.forEach { a ->
            val row = TextView(context).apply {
                text = labels[a]
                textSize = 18f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                val h = dp(18f).toInt()
                val v = dp(8f).toInt()
                setPadding(h, v, h, v)
                setOnClickListener { index = actions.indexOf(a); activate() }
            }
            rows += row
            card.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(4f).toInt()
            })
        }

        card.addView(TextView(context).apply {
            text = t("emu_menu_hint", "◀ ▶ slot  ·  A select  ·  B / L2 back")
            setTextColor(MUTED)
            textSize = 13f
            gravity = Gravity.CENTER
            setPadding(0, dp(14f).toInt(), 0, 0)
        })

        // Scrolls on a screen too low for every row, such as a phone on its side.
        val scroll = ScrollView(context).apply {
            isVerticalScrollBarEnabled = false
            addView(card)
        }
        addView(scroll, LayoutParams(dp(420f).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        confirm = buildConfirm()
        addView(page, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        addView(confirm, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private fun buildConfirm(): FrameLayout {
        val box = FrameLayout(context).apply {
            setBackgroundColor(BG)
            isClickable = true
            visibility = GONE
        }
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = rounded(SURFACE, 20f, EDGE)
            val p = dp(24f).toInt()
            setPadding(p, p, p, p)
        }
        card.addView(TextView(context).apply {
            text = t("emu_quit_title", "Quit DSnes?")
            setTextColor(TEXT)
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
        })
        card.addView(TextView(context).apply {
            text = t("emu_quit_message", "Progress since your last save, in the game or in a state, will be lost.")
            setTextColor(MUTED)
            textSize = 16f
            setPadding(0, dp(10f).toInt(), 0, dp(10f).toInt())
        })
        listOf(
            t("emu_quit_cancel", "Cancel"),
            t("emu_quit_confirm", "Quit"),
        ).forEachIndexed { i, label ->
            val button = TextView(context).apply {
                text = label
                textSize = 18f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                val h = dp(18f).toInt()
                val v = dp(12f).toInt()
                setPadding(h, v, h, v)
                setOnClickListener { confirmIndex = i; activate() }
            }
            confirmButtons += button
            card.addView(button, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                topMargin = dp(6f).toInt()
            })
        }
        box.addView(card, LayoutParams(dp(420f).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        return box
    }

    private val isConfirming get() = confirm.visibility == VISIBLE

    private fun openConfirm() {
        confirmIndex = CANCEL
        refreshConfirm()
        confirm.visibility = VISIBLE
    }

    /** Closes the list or the quit confirmation, if open. Returns true when one was. */
    fun cancelConfirm(): Boolean {
        if (page.close()) return true
        if (!isConfirming) return false
        confirm.visibility = GONE
        return true
    }

    private fun refreshConfirm() {
        confirmButtons.forEachIndexed { i, button ->
            val selected = i == confirmIndex
            button.background = if (selected) rounded(PURPLE, 100f) else null
            button.setTextColor(if (selected) Color.WHITE else TEXT)
        }
    }

    val isOpen get() = visibility == VISIBLE

    fun open() {
        page.close()
        confirm.visibility = GONE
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
        rows.getOrNull(index + delta)?.let { it.requestRectangleOnScreen(android.graphics.Rect(0, 0, it.width, it.height)) }
        if (isConfirming) {
            confirmIndex = (confirmIndex + delta + confirmButtons.size) % confirmButtons.size
            refreshConfirm()
            return
        }
        index = (index + delta + actions.size) % actions.size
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

    fun changeSlot(delta: Int) {
        if (isConfirming || page.isOpen) return
        slot = (slot + delta + SLOTS) % SLOTS
        refresh()
    }

    fun activate() {
        if (page.isOpen) return page.activate()
        if (isConfirming) {
            if (confirmIndex == QUIT) onAction(Action.QUIT, slot) else cancelConfirm()
            return
        }
        val a = actions[index]
        if (a == Action.QUIT) {
            openConfirm()
            return
        }
        if (a == Action.LOAD && !stateFile(slot).exists()) return
        onAction(a, slot)
    }

    fun refresh() {
        slotLabel.text = "◀  ${t("emu_menu_slot", "Slot")} ${slot + 1}  ▶"
        val f = stateFile(slot)
        slotInfo.text = if (f.exists()) {
            DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(f.lastModified()))
        } else {
            t("emu_menu_empty", "Empty")
        }
        rows.forEachIndexed { i, row ->
            if (actions[i] == Action.SPEED) row.text = "${t("emu_menu_speed", "Speed")}: ${speedLabel()}"
            val selected = i == index
            val disabled = actions[i] == Action.LOAD && !f.exists()
            row.background = if (selected) rounded(PURPLE, 100f) else null
            row.setTextColor(
                when {
                    disabled -> if (selected) 0x99FFFFFF.toInt() else 0x669D99A8
                    selected -> Color.WHITE
                    else -> TEXT
                }
            )
        }
    }
}
