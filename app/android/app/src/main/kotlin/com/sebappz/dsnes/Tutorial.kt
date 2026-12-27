package com.sebappz.dsnes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.BitmapDrawable
import android.os.Build
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ImageSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Small boxes over the game, one after another, each beside what it tells about. The game
 * waits meanwhile. They come at every start until the player ticks the box that
 * says not to; after that, only those that are new since then.
 */
class Tutorial(
    context: Context,
    private val text: (String, String) -> String,
    private val onClose: () -> Unit,
) : FrameLayout(context) {
    /** [icon]: drawn in the place of `{icon}`. [gravity]: where the box goes. [name]: one of [PAGES], in the tutorial. */
    class Page(val message: CharSequence, val icon: Icon? = null, val gravity: Int = Gravity.CENTER, val name: String = "")

    /** The box that is ticked not to see these pages again. */
    class Never(val get: () -> Boolean, val set: (Boolean) -> Unit)

    enum class Icon(val draw: (Canvas, Float, Paint) -> Unit) {
        DISK(GamePicture::drawDisk),
        MENU(GamePicture::drawLines),
        GAMEPAD(GamePicture::drawGamepad),
    }

    private val prefs = context.getSharedPreferences("tutorial", Context.MODE_PRIVATE)

    /** The pages the player has asked not to see any more; it can be unticked from the options. */
    private var known: Set<String>
        get() = prefs.getStringSet(KNOWN, null)?.toSet() ?: if (prefs.getBoolean(NEVER, false)) FIRST else emptySet()
        set(names) = prefs.edit().putStringSet(KNOWN, names).apply()

    /** Those to show at the start of the game. */
    fun unseen(pages: List<Page>) = known.let { known -> pages.filter { it.name !in known } }

    /** Unticked, it goes back to what it was, or to none if all were ticked. */
    private fun ownTick(): Never {
        val before = known.takeUnless { it.containsAll(PAGES) } ?: emptySet()
        return Never({ known.containsAll(PAGES) }, { known = if (it) PAGES else before })
    }

    val isOpen get() = visibility == VISIBLE

    private var pages = emptyList<Page>()
    private var heading = ""
    private var wide = false
    private var ticked = Never({ false }, {})
    private var at = 0
    private var chosen = 0

    private val title = label(13f, GameStyle.GOLD, GameStyle.headingFont(context))
    private val message = label(18f, GameStyle.TEXT).apply { setLineSpacing(0f, 1.15f) }
    private val close = button(text("emu_tutorial_close", "Close")) { close() }
    private val next = button(text("emu_tutorial_next", "Next")) { show(at + 1) }
    private val never = button("") {
        ticked.set(!ticked.get())
        refresh()
    }
    private val card = LinearLayout(context).apply {
        orientation = LinearLayout.VERTICAL
        background = GameStyle.window(context)
        isClickable = true
        val p = dp(22f)
        setPadding(p, p, p, p)
        val wide = { top: Float ->
            LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(top) }
        }
        addView(title)
        // The words scroll when they do not fit; the buttons are always there.
        addView(ScrollView(context).apply { addView(message) }, wide(10f).apply { weight = 1f })
        addView(LinearLayout(context).apply {
            for (b in listOf(close, next)) {
                addView(b, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f).apply { if (b === next) marginStart = dp(8f) })
            }
        }, wide(16f))
        addView(never, wide(8f))
    }

    init {
        // Lighter than the menus: what the boxes tell about has to be seen.
        setBackgroundColor(0x70000018)
        isClickable = true
        visibility = GONE
        addView(card)
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    private fun label(size: Float, color: Int, font: Typeface = GameStyle.font(context)) = TextView(context).apply {
        textSize = size
        setTextColor(color)
        typeface = font
    }

    private fun button(name: String, action: () -> Unit) = label(16f, GameStyle.TEXT).apply {
        text = name
        gravity = Gravity.CENTER
        setPadding(dp(10f), dp(9f), dp(10f), dp(9f))
        setOnClickListener { action() }
        lightAtOnce({}) { refresh() }
    }

    private fun buttons() = listOf(close, next, never).filter { it.visibility == VISIBLE }

    fun open(pages: List<Page>) = open(pages, text("emu_tutorial_title", "Tutorial"), ownTick(), false)

    /** Something else told in the same way. [wide]: it has more to say. */
    fun open(pages: List<Page>, title: String, never: Never, wide: Boolean) {
        if (pages.isEmpty()) return
        heading = title
        ticked = never
        this.wide = wide
        message.textSize = if (wide) 16f else 18f
        this.pages = pages
        show(0)
        visibility = VISIBLE
    }

    private fun show(page: Int) {
        at = page.coerceIn(pages.indices)
        val p = pages[at]
        title.text = if (pages.size > 1) "$heading  ${at + 1}/${pages.size}" else heading
        message.text = withIcon(p)
        next.visibility = if (at < pages.lastIndex) VISIBLE else GONE
        chosen = buttons().indexOf(if (at < pages.lastIndex) next else close)
        // Clear of the floating buttons, which are 40 dp wide in their corners.
        val side = dp(62f)
        val room = resources.displayMetrics.widthPixels - 2 * dp(12f)
        val width = dp(if (wide) 560f else WIDTH)
        val besides = room > width + 2 * side
        card.layoutParams = LayoutParams(minOf(width, room), ViewGroup.LayoutParams.WRAP_CONTENT, if (besides) p.gravity else Gravity.CENTER).apply {
            setMargins(if (besides) side else 0, dp(12f), if (besides) side else 0, dp(12f))
        }
        refresh()
    }

    private fun refresh() {
        // Ticked like the choices in the lists.
        never.text = "${if (ticked.get()) "●" else "○"}  ${text("emu_tutorial_never", "Do not show again")}"
        buttons().forEachIndexed { i, b ->
            val on = i == chosen
            b.background = if (b !== never) GameStyle.box(context, selected = on) else if (on) GameStyle.row(context) else null
            b.setTextColor(if (on || (b === never && ticked.get())) GameStyle.GOLD else GameStyle.TEXT)
        }
    }

    private fun withIcon(page: Page): CharSequence {
        val icon = page.icon
        val place = page.message.toString().indexOf(MARK)
        if (icon == null || place < 0) return page.message
        val side = dp(30f)
        val picture = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        Canvas(picture).let { canvas ->
            GameStyle.box(context).apply { setBounds(0, 0, side, side) }.draw(canvas)
            icon.draw(canvas, side.toFloat(), Paint().apply { color = GameStyle.TEXT })
        }
        val drawable = BitmapDrawable(resources, picture).apply { setBounds(0, 0, side, side) }
        return SpannableString(page.message).apply {
            val align = if (Build.VERSION.SDK_INT >= 29) ImageSpan.ALIGN_CENTER else ImageSpan.ALIGN_BOTTOM
            setSpan(ImageSpan(drawable, align), place, place + MARK.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }

    // ---- gamepad ----

    fun move(delta: Int) {
        chosen = (chosen + delta).mod(buttons().size)
        refresh()
    }

    fun activate() {
        buttons().getOrNull(chosen)?.performClick()
    }

    /** Returns true when it was open. */
    fun close(): Boolean {
        if (!isOpen) return false
        visibility = GONE
        onClose()
        return true
    }

    companion object {
        /** Those there were when all that was kept was whether the player had ticked the box. */
        private val FIRST = setOf("swipe", "swap", "disk", "menu", "touch", "cloud", "pad")

        /** All of them. A new one is seen once more by whoever had ticked the box. */
        val PAGES = FIRST + setOf("controls", "shortcut")

        private const val MARK = "{icon}"
        private const val NEVER = "never"
        private const val KNOWN = "known"
        private const val WIDTH = 400f
    }
}
