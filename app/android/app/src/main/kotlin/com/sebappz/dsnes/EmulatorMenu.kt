package com.sebappz.dsnes

import android.content.Context
import android.graphics.Rect
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.io.File
import java.text.DateFormat
import java.util.Date

/**
 * Pause menu of the in-app emulator, opened with L2: continue, save state,
 * load state (4 slots and 3 saved by themselves, picked with left / right), restart the game, exit to
 * the library and quit DSnes, which asks first.
 *
 * Gamepad only: [move] / [changeSlot] / [activate] are called by
 * [EmulatorActivity]. Texts come translated from Dart ([texts], keys
 * `emu_menu_*`), with English fallbacks. Colors are in [GameStyle].
 */
class EmulatorMenu(
    context: Context,
    private val texts: Bundle?,
    private val stateFile: (slot: Int) -> File,
    private val hidden: Set<Action> = emptySet(),
    private val speedLabel: () -> String = { "X1" },
    private val onAction: (Action, slot: Int) -> Unit,
) : FrameLayout(context) {

    enum class Action { RESUME, SAVE, LOAD, SPEED, PICTURE, COMFORTS, SAVE_FILE, CHEATS, LANGUAGE, RESET, EXIT, QUIT }

    companion object {
        const val SLOTS = 4
        /** After them, only to load. */
        private const val AUTO_SLOTS = 3
        private const val CANCEL = 0
        private const val QUIT = 1
        private const val TEXT = GameStyle.TEXT
        private const val MUTED = GameStyle.MUTED
        private val DOTS = intArrayOf(0xFF4C7EE8.toInt(), 0xFFE5484D.toInt(), 0xFF3DBA6A.toInt(), 0xFFF5C02E.toInt())
    }

    private val actions = Action.entries.filter { it !in hidden }
    private var index = 0
    private var before = 0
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
    private val slotPicture: ImageView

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

        // Slot picker.
        val slotBox = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GameStyle.box(context)
            val p = dp(14f).toInt()
            setPadding(p, p / 2, p, p / 2)
        }
        slotLabel = TextView(context).apply {
            typeface = GameStyle.headingFont(context)
            setTextColor(GameStyle.SKY)
            textSize = 12f
        }
        slotInfo = TextView(context).apply {
            typeface = GameStyle.font(context)
            setTextColor(MUTED)
            textSize = 14f
        }
        slotPicture = ImageView(context).apply { scaleType = ImageView.ScaleType.FIT_CENTER }
        slotBox.orientation = LinearLayout.HORIZONTAL
        slotBox.gravity = Gravity.CENTER_VERTICAL
        slotBox.addView(slotPicture, LinearLayout.LayoutParams(dp(96f).toInt(), dp(72f).toInt()).apply { marginEnd = dp(14f).toInt() })
        slotBox.addView(LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            addView(slotLabel)
            addView(slotInfo)
        })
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
            Action.COMFORTS to t("emu_menu_comforts", "Comforts"),
            Action.SAVE_FILE to t("emu_menu_savefile", "Save file"),
            Action.CHEATS to t("emu_menu_cheats", "Cheats"),
            Action.LANGUAGE to t("emu_menu_language", "Language"),
            Action.RESET to t("emu_menu_reset", "Restart game"),
            Action.EXIT to t("emu_menu_exit", "Back to start"),
            Action.QUIT to t("emu_menu_quit", "Close the game"),
        )
        actions.forEach { a ->
            val row = TextView(context).apply {
                typeface = GameStyle.headingFont(context)
                text = labels[a]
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
            text = t("emu_menu_hint", "◀ ▶ slot  ·  A select  ·  B / L2 back")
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
            addView(BackBox(context) { onAction(Action.RESUME, slot) }, LayoutParams(dp(BackBox.WIDTH).toInt(), dp(BackBox.HEIGHT).toInt(), Gravity.BOTTOM or Gravity.END).apply {
                marginEnd = dp(20f).toInt()
                bottomMargin = dp(20f).toInt()
            })
        }, LayoutParams(dp(420f).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))

        confirm = buildConfirm()
        addView(page, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        addView(confirm, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
    }

    private fun buildConfirm(): FrameLayout {
        val box = FrameLayout(context).apply {
            setBackgroundColor(GameStyle.BACKDROP)
            isClickable = true
            visibility = GONE
        }
        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            background = GameStyle.window(context)
            val p = dp(24f).toInt()
            setPadding(p, p, p, p)
        }
        card.addView(TextView(context).apply {
            typeface = GameStyle.headingFont(context)
            text = t("emu_quit_title", "Close the game?")
            setTextColor(TEXT)
            textSize = 14f
        })
        card.addView(TextView(context).apply {
            typeface = GameStyle.font(context)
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
                typeface = GameStyle.headingFont(context)
                text = label
                textSize = 12f
                val h = dp(18f).toInt()
                val v = dp(12f).toInt()
                setPadding(h, v, h, v)
                setOnClickListener { confirmIndex = i; activate() }
                lightAtOnce({ confirmIndex = i; refreshConfirm() }) { refreshConfirm() }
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
            button.background = if (selected) GameStyle.row(context) else null
            button.setTextColor(if (selected) GameStyle.GOLD else TEXT)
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
        slot = (slot + delta + SLOTS + AUTO_SLOTS) % (SLOTS + AUTO_SLOTS)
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
        if (a == Action.SAVE && slot >= SLOTS) return
        onAction(a, slot)
    }

    fun refresh() {
        val name = if (slot < SLOTS) "${t("emu_menu_slot", "Slot")} ${slot + 1}" else "${t("emu_menu_auto", "Automatic")} ${slot - SLOTS + 1}"
        slotLabel.text = "◀  $name  ▶"
        val f = stateFile(slot)
        val picture = if (f.exists()) StatePicture.of(f) else null
        slotPicture.setImageBitmap(picture)
        slotPicture.visibility = if (picture == null) GONE else VISIBLE
        slotInfo.text = if (f.exists()) {
            DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.SHORT).format(Date(f.lastModified()))
        } else {
            t("emu_menu_empty", "Empty")
        }
        rows.forEachIndexed { i, row ->
            if (actions[i] == Action.SPEED) row.text = "${t("emu_menu_speed", "Speed")}: ${speedLabel()}"
            val selected = i == index
            val disabled = actions[i] == Action.LOAD && !f.exists() || actions[i] == Action.SAVE && slot >= SLOTS
            row.background = if (selected) GameStyle.row(context) else null
            row.setTextColor(
                when {
                    disabled -> if (selected) 0x99FFFFFF.toInt() else 0x80B4B6D6.toInt()
                    selected -> GameStyle.GOLD
                    else -> TEXT
                }
            )
        }
    }
}
