package com.sebappz.dsnes

import android.app.Presentation
import android.content.Context
import android.graphics.PixelFormat
import android.os.Build
import android.os.Bundle
import android.view.Display
import android.view.ViewGroup
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine

/**
 * A window on the bottom display that hosts the bottom FlutterEngine.
 *
 * Both implementations use the same window flags (see docs/PLAN.md
 * "Focus and input" for device results):
 *  - FLAG_NOT_FOCUSABLE: never takes input focus, so key and gamepad events
 *    keep going to the game on the top display. Touches still arrive.
 *  - FLAG_NOT_TOUCH_MODAL: touches outside go to the windows behind
 *    (implied by NOT_FOCUSABLE; explicit for clarity).
 *  - FLAG_KEEP_SCREEN_ON: the bottom screen should not dim mid-game.
 */
interface BottomWindow {
    fun visible(): Boolean
    fun show()
    fun dismiss()
    fun setOnDismissListener(listener: () -> Unit)

    /**
     * Lets the window take input focus, so the system keyboard can open for a text field; off
     * again, the game's buttons keep going to the game. Windows that already live in a focusable
     * activity have nothing to change.
     */
    fun setFocusable(focusable: Boolean) {}

    /** What the window holds: the panel, or the game while they have changed places. */
    val table: SwipeFrame? get() = null

    /** Whether the panel has drawn something. */
    val ready: Boolean get() = true

    /** Takes the panel out of the window, or puts it back. */
    fun showPanel(shown: Boolean) {}
}

internal const val BOTTOM_WINDOW_FLAGS =
    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
        WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
        WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON

/**
 * Activity mode: a real [android.app.Presentation] owned by the activity.
 * Android hides it when the activity stops.
 */
class BottomScreenPresentation(
    context: Context,
    display: Display,
    private val engine: FlutterEngine,
) : Presentation(context, display), BottomWindow {

    private var screen: BottomScreenView? = null
    override var table: SwipeFrame? = null
        private set

    init {
        window?.addFlags(BOTTOM_WINDOW_FLAGS)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        table = SwipeFrame(context).also(::setContentView)
        showPanel(true)
    }

    override fun showPanel(shown: Boolean) {
        val box = table ?: return
        screen?.let {
            it.detach()
            box.removeView(it.root)
        }
        screen = if (shown) BottomScreenView(context).also { it.putIn(box, engine) } else null
    }

    override fun onStop() {
        screen?.detach()
        screen = null
        table = null
        super.onStop()
    }

    override fun visible(): Boolean = isShowing
    override val ready get() = screen?.ready != false

    override fun setOnDismissListener(listener: () -> Unit) {
        super.setOnDismissListener { listener() }
    }

    override fun setFocusable(focusable: Boolean) {
        val w = window ?: return
        if (focusable) {
            w.clearFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
            w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        } else {
            w.addFlags(WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE)
        }
    }
}

/**
 * Service mode: a TYPE_APPLICATION_OVERLAY window added straight to the
 * bottom display's WindowManager. A Presentation can't be used here: on
 * Android 11+ it builds a window context of type TYPE_PRESENTATION, and
 * switching it to the overlay type fails with "Window type mismatch"
 * (seen on the emulator). Needs "display over other apps".
 */
class BottomOverlayWindow(
    context: Context,
    display: Display,
    private val engine: FlutterEngine,
) : BottomWindow {

    private val windowContext: Context =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            context.createDisplayContext(display)
                .createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else {
            context.createDisplayContext(display)
        }
    private val wm = windowContext.getSystemService(WindowManager::class.java)
    private var view: BottomScreenView? = null
    override var table: SwipeFrame? = null
        private set
    private var params: WindowManager.LayoutParams? = null
    private var onDismiss: (() -> Unit)? = null

    override fun visible(): Boolean = table != null
    override val ready get() = view?.ready != false

    override fun showPanel(shown: Boolean) {
        val box = table ?: return
        view?.let {
            it.detach()
            box.removeView(it.root)
        }
        view = if (shown) BottomScreenView(windowContext).also { it.putIn(box, engine) } else null
    }

    override fun setFocusable(focusable: Boolean) {
        val v = table ?: return
        val lp = params ?: return
        if (focusable) {
            lp.flags = lp.flags and WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE.inv()
            lp.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
        } else {
            lp.flags = lp.flags or WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
        }
        wm.updateViewLayout(v, lp)
    }

    override fun show() {
        if (table != null) return
        val v = SwipeFrame(windowContext)
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            BOTTOM_WINDOW_FLAGS or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.OPAQUE,
        )
        lp.title = "Bottom screen"
        wm.addView(v, lp)
        table = v
        showPanel(true)
        params = lp
    }

    override fun dismiss() {
        val v = table ?: return
        view?.detach()
        view = null
        table = null
        params = null
        wm.removeView(v)
        onDismiss?.invoke()
    }

    override fun setOnDismissListener(listener: () -> Unit) {
        onDismiss = listener
    }
}

/**
 * One screen: the panel inside the emulator's own layout, under the game or in its place.
 * [parent] is the emulator's panel area.
 */
class BottomInlineView(
    private val parent: ViewGroup,
    private val engine: FlutterEngine,
) : BottomWindow {

    private var view: BottomScreenView? = null
    private var onDismiss: (() -> Unit)? = null

    override fun visible(): Boolean = view != null
    override val ready get() = view?.ready != false

    override fun show() {
        if (view != null) return
        val v = BottomScreenView(parent.context)
        v.putIn(parent, engine)
        view = v
    }

    override fun dismiss() {
        val v = view ?: return
        view = null
        v.detach()
        parent.removeView(v.root)
        onDismiss?.invoke()
    }

    override fun setOnDismissListener(listener: () -> Unit) {
        onDismiss = listener
    }
}
