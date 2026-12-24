package com.sebappz.dsnes

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.os.SystemClock
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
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
    /** Languages of the game, at the top. */
    private val languages: List<Language>,
    heading: String,
    /** One screen held upright: the options go in rows over the picture. */
    private val upright: Boolean = false,
    /** Shown while the title picture is made. It has no title on it: [heading] goes over it. */
    cover: Bitmap? = null,
) : FrameLayout(context) {
    class Language(val label: String, val chosen: Boolean, val pick: () -> Unit)

    /** Rows (top, bottom) the title may use; null = the whole height. */
    var area: Pair<Int, Int>? = null
    private val content = FrameLayout(context)
    val page = MenuListPage(context)
    private val buttons = mutableListOf<TextView>()
    private var index = 0
    private var opened = 0L

    /** The title is not to be seen yet, nor its music heard. */
    var covered = true
        private set
    private var before = 0

    /** Shown until the title picture is ready, only the first time. */
    private val waiting = TextView(context).apply {
        setTextColor(if (cover == null) MUTED else GameStyle.TEXT)
        textSize = 15f
        typeface = GameStyle.font(context)
        gravity = Gravity.CENTER
        visibility = GONE
    }
    private val name = TextView(context).apply {
        text = heading
        setTextColor(Color.WHITE)
        textSize = 34f
        typeface = GameStyle.headingFont(context)
        gravity = Gravity.CENTER
        visibility = GONE
    }

    private val art = cover?.let {
        ImageView(context).apply {
            setImageBitmap(it)
            scaleType = if (upright) ImageView.ScaleType.FIT_CENTER else ImageView.ScaleType.CENTER_CROP
            visibility = GONE
        }
    }

    private val version = TextView(context)

    /** In the corner, and by touch to where it is installed; with the gamepad, from the options. */
    fun showNew(message: String, open: () -> Unit) {
        version.text = message
        version.maxWidth = dp(140f)  // beside the options
        version.gravity = Gravity.CENTER
        version.setTextColor(GameStyle.GOLD)
        version.background = GameStyle.box(context)
        version.setPadding(dp(10f), dp(5f), dp(10f), dp(5f))
        version.setOnClickListener { if (!page.isOpen) open() }
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    init {
        if (art != null) {
            content.addView(art, LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            name.textSize = if (upright) 18f else 26f
            name.setTextColor(GameStyle.GOLD)
            name.setShadowLayer(1f, dp(2f).toFloat(), dp(2f).toFloat(), Color.BLACK)
            name.setLineSpacing(0f, 1.4f)
            name.maxWidth = resources.displayMetrics.widthPixels / 2
            content.addView(name, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP or Gravity.START).apply {
                marginStart = dp(24f)
                topMargin = dp(if (upright) 72f else 64f)
            })
            waiting.background = GameStyle.box(context)
            waiting.setPadding(dp(14f), dp(7f), dp(14f), dp(7f))
        } else {
            content.addView(LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                addView(name)
                addView(waiting)
            }, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        }
        // The options do not fit side by side, and less upright (a phone).
        val first = if (upright) minOf(3, options.size) else 4  // in the first row; then, upright, two in each
        val rows = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
        }
        // Over the art the message goes with the options, not in the middle of it.
        if (art != null) rows.addView(waiting, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        val line = List(if (upright) 1 + (options.size - first + 1) / 2 else if (options.size > first) 2 else 1) {
            // The gap is the line's: a margin on centred buttons would cut their lower edge.
            LinearLayout(context).apply {
                gravity = Gravity.CENTER
                setPadding(0, dp(4f), 0, 0)
            }.also { rows.addView(it, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)) }
        }
        fun button(i: Int, label: String) = TextView(context).apply {
            text = label
            textSize = if (upright) 9.5f else 11.5f
            maxLines = 1
            typeface = GameStyle.headingFont(context)
            gravity = Gravity.CENTER
            setPadding(dp(16f), dp(8f), dp(16f), dp(8f))
            setOnClickListener { index = i; activate() }
            lightAtOnce({ before = index; index = i; refresh() }) { index = before; refresh() }
            buttons += this
        }
        options.forEachIndexed { i, (label, _) ->
            val button = button(i, label)
            line[if (i < first) 0 else if (upright) 1 + (i - first) / 2 else 1].addView(button, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply {
                marginStart = dp(4f)
                marginEnd = dp(4f)
            })
        }
        content.addView(rows, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL).apply {
            bottomMargin = dp(if (upright) 26f else 12f)  // upright, the version goes under them
        })
        // In the corner: the Japanese logo reaches the top.
        val corner = LinearLayout(context)
        languages.forEachIndexed { i, language ->
            corner.addView(button(options.size + i, language.label), LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT).apply {
                marginStart = dp(8f)
            })
        }
        content.addView(corner, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP or Gravity.END).apply {
            topMargin = dp(12f)
            marginEnd = dp(12f)
        })
        content.addView(version.apply {
            text = "v${Updates.installed(context)}"
            textSize = 14f
            typeface = GameStyle.font(context)
            setTextColor(GameStyle.TEXT)
            setShadowLayer(1f, dp(1f).toFloat(), dp(1f).toFloat(), Color.BLACK)
        }, LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM or Gravity.END).apply {
            bottomMargin = dp(4f)
            marginEnd = dp(12f)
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
        waiting.text = message
        waiting.visibility = if (message.isNullOrEmpty()) GONE else VISIBLE
        name.visibility = if (message == null) GONE else VISIBLE
        val now = SystemClock.uptimeMillis()
        if (opened == 0L) opened = now
        // The title may be there at once: the drawing is still seen for a moment.
        covered = message != null || (art != null && now - opened < ART_MS)
        art?.visibility = if (covered) VISIBLE else GONE
        if (art != null) name.visibility = art.visibility
        if (!covered) art?.setImageDrawable(null)
    }

    fun move(delta: Int) {
        if (page.isOpen) return page.move(delta)
        index = (index + delta + buttons.size) % buttons.size
        refresh()
    }

    fun activate() {
        if (page.isOpen) return page.activate()
        refresh()
        if (index < options.size) options[index].second() else languages[index - options.size].pick()
    }

    private fun refresh() = buttons.forEachIndexed { i, b ->
        val language = languages.getOrNull(i - options.size)
        b.setTextColor(if (i == index || language?.chosen == true) GameStyle.GOLD else GameStyle.TEXT)
        b.background = GameStyle.box(context, selected = i == index)
    }

    private companion object {
        const val MUTED = GameStyle.MUTED
        const val ART_MS = 3000L
    }
}
