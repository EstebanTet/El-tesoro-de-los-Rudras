package com.sebappz.dsnes

import android.content.Context
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Display
import android.view.View
import android.view.ViewGroup
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Owns the bottom screen: a second FlutterEngine (Dart entry point
 * `bottomScreenMain`) shown in an [android.app.Presentation] on the
 * secondary display.
 *
 * Two hosts share this code:
 *  - activity mode: the Presentation belongs to [MainActivity]. Simple, but
 *    Android hides an activity's windows when the activity stops, which is
 *    what happens once the game is in front.
 *  - service mode: [BottomScreenService] (a foreground service) owns the
 *    bottom window, a TYPE_APPLICATION_OVERLAY window added through a window
 *    context of the bottom display ([BottomOverlayWindow]). It needs
 *    "display over other apps" but survives the activity stopping.
 *
 * All calls happen on the main thread.
 */
object BottomScreenController {
    private const val TAG = "DSnesBottom"
    const val ENTRY_POINT = "bottomScreenMain"

    /** Channel to the top (main activity) engine; null while no activity. */
    var mainChannel: MethodChannel? = null

    private var engine: FlutterEngine? = null
    private var bottomChannel: MethodChannel? = null
    private var presentation: BottomWindow? = null
    private var host: Context? = null
    private val main = Handler(Looper.getMainLooper())

    /** True while the engine runs for a panel inside the emulator (one
     *  screen, upright): the Dart side scales the panel to fit. */
    private var engineInline = false

    // ---- the two screens change places (CardDeal) ----

    /** The panel while it is in the game's window, and the box there. */
    private var raised: Pair<BottomScreenView, ViewGroup>? = null
    private var onLost: (() -> Unit)? = null

    /** The lower window's content; null with one screen. */
    val table: SwipeFrame? get() = presentation?.table

    /** Whether the panel has something to show, wherever it is. */
    val panelReady: Boolean get() = (raised?.first?.ready ?: presentation?.ready) != false

    /** Moves the panel to [box] and gives its place to [game]. [lost]: the lower window has closed. */
    fun raise(box: ViewGroup, game: View, lost: () -> Unit): Boolean {
        val window = presentation ?: return false
        val table = window.table ?: return false
        val eng = engine ?: return false
        if (raised != null) return false
        window.setFocusable(false)
        window.showPanel(false)
        table.hasGame = true
        table.addView(game, 0, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        raised = BottomScreenView(box.context).also { it.putIn(box, eng) } to box
        onLost = lost
        return true
    }

    /** Puts the panel back in its window, instead of [game]. */
    fun lower(game: View) {
        takeRaised()
        presentation?.table?.run {
            hasGame = false
            removeView(game)
        }
        presentation?.showPanel(true)
    }

    private fun takeRaised(): Boolean {
        val (view, box) = raised ?: return false
        raised = null
        onLost = null
        view.detach()
        box.removeView(view.root)
        return true
    }

    /** Latest AppConfig JSON from Dart (entry-point arg for a new engine). */
    var lastConfig: String = "{}"

    /** Language of the game being played ("es", "en", "ja"), for the panel's own texts. */
    var gameLanguage: String? = null

    private fun withLanguage(json: String): String = try {
        org.json.JSONObject(json).apply { gameLanguage?.let { put("gameLanguage", it) } }.toString()
    } catch (_: org.json.JSONException) {
        json
    }

    /** The built-in emulator unlocked an achievement: the bottom screen's list reloads. */
    fun achievementUnlocked() {
        main.post { bottomChannel?.invokeMethod("achievementUnlocked", null) }
    }

    val isShowing: Boolean get() = presentation?.visible() == true

    /**
     * Display id chosen for the panel in the Dart settings, or [AUTO_DISPLAY]
     * for the display that is not the default one. With the default display
     * picked, the game goes on the other one (devices whose main display is
     * the lower one).
     */
    @Volatile var panelDisplayId = AUTO_DISPLAY

    const val AUTO_DISPLAY = -1

    /**
     * The display that is not the main one: one in the presentation category
     * if Android reports it, otherwise any display that is not the default.
     * The AYANEO Pocket DS lists its main (top) display in the presentation
     * category too, so the default display is always skipped.
     */
    fun findSecondaryDisplay(context: Context): Display? {
        val dm = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        return dm.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION)
            .firstOrNull { it.displayId != Display.DEFAULT_DISPLAY }
            ?: dm.displays.firstOrNull { it.displayId != Display.DEFAULT_DISPLAY }
    }

    /**
     * The display for the panel: the one chosen in the settings if Android
     * still reports it, otherwise the secondary one. Null without a second
     * display (nowhere to put the game).
     */
    fun findBottomDisplay(context: Context): Display? {
        val secondary = findSecondaryDisplay(context) ?: return null
        if (panelDisplayId == AUTO_DISPLAY) return secondary
        val dm = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        return dm.getDisplay(panelDisplayId) ?: secondary
    }

    /**
     * True when the panel goes on the default display, so the game (and the
     * built-in emulator's task) goes on another one.
     */
    fun panelOnDefaultDisplay(context: Context): Boolean =
        findBottomDisplay(context)?.displayId == Display.DEFAULT_DISPLAY

    /**
     * The display games are launched on: the default one, or with the panel
     * there, the first other display.
     */
    fun gameDisplayId(context: Context): Int {
        if (!panelOnDefaultDisplay(context)) return Display.DEFAULT_DISPLAY
        return findSecondaryDisplay(context)?.displayId ?: Display.DEFAULT_DISPLAY
    }

    fun describeDisplays(context: Context): List<Map<String, Any>> {
        val dm = context.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val presentationIds = dm.getDisplays(DisplayManager.DISPLAY_CATEGORY_PRESENTATION)
            .map { it.displayId }.toSet()
        return dm.displays.map { d ->
            mapOf(
                "id" to d.displayId,
                "name" to d.name,
                "width" to d.mode.physicalWidth,
                "height" to d.mode.physicalHeight,
                "refreshRate" to d.refreshRate.toDouble(),
                "isDefault" to (d.displayId == Display.DEFAULT_DISPLAY),
                "isPresentation" to presentationIds.contains(d.displayId),
            )
        }
    }

    /**
     * Shows the bottom screen using [host] as the Presentation's context.
     * Returns null on success or an error code (a translation key on the
     * Dart side).
     */
    fun show(host: Context, overlay: Boolean): String? {
        if (isShowing) return null
        val display = findBottomDisplay(host) ?: return "no_secondary_display"
        val eng = ensureEngine(host.applicationContext, inline = false)
        return try {
            val p: BottomWindow = if (overlay) {
                BottomOverlayWindow(host, display, eng)
            } else {
                BottomScreenPresentation(host, display, eng)
            }
            p.setOnDismissListener {
                if (presentation === p) {
                    presentation = null
                    destroyEngine()
                    notifyState(null)
                }
            }
            p.show()
            presentation = p
            this.host = host
            notifyState(null)
            null
        } catch (e: Exception) {
            // BadTokenException / permission denied for the overlay type, etc.
            Log.e(TAG, "Could not show bottom screen", e)
            destroyEngine()
            notifyState("bottom_failed")
            "bottom_failed"
        }
    }

    /**
     * Makes sure the bottom screen stays up while [activity] is in front.
     * An overlay window (service mode) already survives; a Presentation owned
     * by another activity would be hidden when that activity stops, so it is
     * moved to [activity].
     */
    fun showFor(activity: Context) {
        val p = presentation
        if (p is BottomOverlayWindow && p.visible()) return
        if (p != null && host === activity) return
        if (p != null) hide()
        // With the panel on the main display the emulator is on the other
        // one: a Presentation owned by the emulator cannot be added there
        // (InvalidDisplayException), an overlay window can.
        if (panelOnDefaultDisplay(activity)) {
            if (!Settings.canDrawOverlays(activity)) {
                notifyState("overlay_permission_needed")
                return
            }
            show(activity, overlay = true)
            return
        }
        show(activity, overlay = false)
    }

    /**
     * One screen: shows the panel in [container], a view of the emulator's layout.
     */
    fun showInline(container: ViewGroup) {
        if (presentation != null) hide()
        val eng = ensureEngine(container.context.applicationContext, inline = true)
        val p = BottomInlineView(container, eng)
        p.setOnDismissListener {
            if (presentation === p) {
                presentation = null
                destroyEngine()
                notifyState(null)
            }
        }
        p.show()
        presentation = p
        host = container.context
        notifyState(null)
    }

    /** Activity mode: the Presentation cannot outlive its activity. */
    fun hideIfHostedBy(context: Context) {
        if (host === context) hide()
    }

    fun hide() {
        val p = presentation
        presentation = null
        host = null
        p?.dismiss()
        destroyEngine()
        notifyState(null)
    }

    /** Closes the panel and its foreground service, if any. */
    fun hideAll(context: Context) {
        BottomScreenService.stop(context)
        hide()
    }

    fun sendConfig(json: String) {
        lastConfig = json
        bottomChannel?.invokeMethod("config", withLanguage(json))
    }

    fun notifyState(error: String?) {
        main.post {
            mainChannel?.invokeMethod(
                "onBottomStateChanged",
                mapOf("showing" to isShowing, "error" to error),
            )
        }
    }

    private fun ensureEngine(appContext: Context, inline: Boolean): FlutterEngine {
        engine?.let {
            if (engineInline == inline) return it
            destroyEngine()
        }
        engineInline = inline
        val loader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(appContext)
        }
        loader.ensureInitializationComplete(appContext, null)
        // Plugins (get_storage's path_provider, ...) register automatically.
        val eng = FlutterEngine(appContext)
        val channel = MethodChannel(eng.dartExecutor.binaryMessenger, "com.sebappz.dsnes/bottom")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setFocusable" -> {
                    // A text field on the panel needs the keyboard (see BottomWindow.setFocusable).
                    val on = call.arguments as? Boolean ?: false
                    main.post { if (raised == null) presentation?.setFocusable(on) }
                    result.success(null)
                }
                "hideSelf" -> {
                    // No game for a while (see PanelIdleWatch): close the
                    // panel and, in service mode, its service.
                    result.success(null)
                    main.post { hideAll(appContext) }
                }
                else -> result.notImplemented()
            }
        }
        bottomChannel = channel
        // In-app emulator state and work RAM for the profile engine.
        MethodChannel(eng.dartExecutor.binaryMessenger, "com.sebappz.dsnes/emu")
            .setMethodCallHandler { call, result -> EmuNative.handle(call, result) }
        // The achievements tab asks whether the emulator is logged in (status only; login happens in Settings).
        val ra = RaChannel.of(appContext)
        MethodChannel(eng.dartExecutor.binaryMessenger, RaChannel.NAME)
            .setMethodCallHandler(ra::handle)
        eng.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRY_POINT),
            if (inline) listOf(withLanguage(lastConfig), "inline") else listOf(withLanguage(lastConfig)),
        )
        engine = eng
        return eng
    }

    private fun destroyEngine() {
        val lost = onLost
        if (takeRaised()) lost?.invoke()
        bottomChannel = null
        engine?.destroy()
        engine = null
    }
}
