package com.sebappz.dsnes

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

/**
 * The small "achievement unlocked" notice over the game. It never takes
 * focus or touches: it is not focusable and ignores touch, so the game and
 * the gamepad keep working. Notices wait their turn, one at a time.
 */
class RaUnlockBanner(private val activity: Activity) {
    companion object {
        private const val SHOW_MS = 4_000L
        private const val ICON_DP = 40
        private const val PAD_DP = 8
        private const val MARGIN_DP = 12
        private const val CORNER_DP = 8
        private const val MAX_WIDTH_DP = 360
        private const val BACKGROUND = 0xE6202020.toInt()
        private const val DESCRIPTION_COLOR = 0xFFCCCCCC.toInt()
    }

    private val main = Handler(Looper.getMainLooper())
    private val queue = ArrayDeque<RaEvent>()
    private var current: View? = null
    private val density = activity.resources.displayMetrics.density

    /** Safe to call from any thread. */
    fun show(event: RaEvent) {
        main.post {
            queue.addLast(event)
            if (current == null) showNext()
        }
    }

    fun dispose() {
        main.removeCallbacksAndMessages(null)
        queue.clear()
        current?.let { (it.parent as? ViewGroup)?.removeView(it) }
        current = null
    }

    private fun showNext() {
        val event = queue.removeFirstOrNull() ?: return
        val icon = ImageView(activity).apply {
            scaleType = ImageView.ScaleType.FIT_CENTER
            visibility = View.GONE
        }
        val view = build(event, icon)
        current = view
        activity.addContentView(
            view,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                Gravity.TOP or Gravity.CENTER_HORIZONTAL,
            ).apply { topMargin = dp(MARGIN_DP) },
        )
        loadIcon(event.badgeUrl, view, icon)
        main.postDelayed({
            (view.parent as? ViewGroup)?.removeView(view)
            if (current === view) current = null
            showNext()
        }, SHOW_MS)
    }

    private fun build(event: RaEvent, icon: ImageView): View {
        val texts = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            addView(label(event.title, 15f, Color.WHITE, bold = true))
            if (event.description.isNotEmpty()) addView(label(event.description, 12f, DESCRIPTION_COLOR))
            addView(label("${event.points} pts", 12f, Color.WHITE))
        }
        return LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(PAD_DP), dp(PAD_DP), dp(PAD_DP), dp(PAD_DP))
            background = GradientDrawable().apply {
                setColor(BACKGROUND)
                cornerRadius = dp(CORNER_DP).toFloat()
            }
            isFocusable = false
            isClickable = false
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
            addView(icon, LinearLayout.LayoutParams(dp(ICON_DP), dp(ICON_DP)).apply { marginEnd = dp(PAD_DP) })
            addView(texts)
        }
    }

    private fun label(text: String, sizeSp: Float, color: Int, bold: Boolean = false) =
        TextView(activity).apply {
            this.text = text
            textSize = sizeSp
            setTextColor(color)
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.END
            // Wide titles wrap instead of running off a small screen.
            maxWidth = dp(MAX_WIDTH_DP)
            if (bold) setTypeface(typeface, android.graphics.Typeface.BOLD)
            isFocusable = false
        }

    private fun loadIcon(url: String, owner: View, target: ImageView) {
        if (!RaHttpClient.isAllowed(url)) return
        RaHttpClient.async {
            val response = RaHttpClient.fetch(url, null, null, RaHttpClient.MAX_ICON_BYTES)
            if (response.status != 200) return@async
            val bitmap: Bitmap = BitmapFactory.decodeByteArray(response.body, 0, response.body.size)
                ?: return@async
            main.post {
                if (current === owner) {
                    target.setImageBitmap(bitmap)
                    target.visibility = View.VISIBLE
                }
            }
        }
    }

    private fun dp(value: Int): Int = (value * density).toInt()
}
