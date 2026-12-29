package com.sebappz.dsnes

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.view.Gravity
import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.SurfaceHolder
import android.view.View
import android.view.ViewGroup
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import android.widget.Toast
import java.io.File
import java.util.zip.CRC32

/**
 * Runs the game (libdsnes_emu.so, see src/main/cpp) on the top screen, with its
 * title screen ([StartMenu]) and pause menu ([EmulatorMenu], with L2). Back asks before leaving.
 *
 * Sound plays through AAudio (see dsnes_emu.cpp). The bottom screen is shown
 * as a Presentation owned by this activity unless the overlay service already
 * shows it; its engine reads work RAM through [EmuNative]. SELECT + START also
 * asks to leave.
 *
 * It is played with a finger on the picture ([GamePicture]) or with a gamepad. A swipe along
 * the right side makes the game and its panel change places ([changeScreens]).
 */
class EmulatorActivity : Activity() {

    companion object {
        internal var running: EmulatorActivity? = null
            private set
        private var afterClose: (() -> Unit)? = null

        /** Closes the game that is running, if any, and calls [then] once it has unloaded. */
        fun closeRunning(then: () -> Unit) {
            val game = running
            if (game == null) {
                then()
            } else {
                afterClose = then
                game.finish()
            }
        }

        const val EXTRA_ROM = "rom"
        const val EXTRA_ERROR_TEXT = "errorText"
        const val EXTRA_CONFIG = "config"
        const val EXTRA_GAME_NAME = "gameName"
        const val EXTRA_SHOW_BOTTOM = "showBottom"
        /** Bundle of translated `emu_*` strings for the pause menu. */
        const val EXTRA_TEXTS = "texts"

        /** Bundle of Android key code (as a string) -> libretro joypad bit,
         *  from Settings → Controls. Empty or missing: [KEYS]. */
        const val EXTRA_KEYS = "keys"

        /** One screen (a phone): "portrait" or "landscape"; absent with two
         *  screens. */
        private const val PICTURES = "rudra-titles"
        const val EXTRA_PHONE_LAYOUT = "phoneLayout"

        /** Volume in percent while fast-forwarding (Settings → Emulator):
         *  100 normal, 30 low, 0 silent. */
        const val EXTRA_FF_VOLUME = "fastForwardVolume"
        /** A walkthrough on the web; empty: the menu does not offer any. */
        const val GUIDE_URL = "https://gamefaqs.gamespot.com/snes/564407-rudra-no-hihou/faqs/52802"
        const val NOTICE_MS = 2500L

        /** States: the player's slots, then those saved by themselves and the one of leaving. */
        const val SLOTS = 6
        const val AUTO_SLOTS = 3
        const val EXIT_SLOT = SLOTS + AUTO_SLOTS

        /** One screen: there is a panel, under the game upright and in its place on its side. */
        const val EXTRA_INLINE_PANEL = "inlinePanel"
        /** Path of a Slang preset (.slangp) for the top screen; absent = no shader. */
        const val EXTRA_SHADER = "shader"
        /** Its id in [ShaderStore]. */
        const val EXTRA_SHADER_ID = "shaderId"
        /** Shader on the bottom (companion) screen too; on unless the user switched it off. */
        const val EXTRA_SHADER_BOTTOM = "shaderBottom"

        // libretro RETRO_DEVICE_ID_JOYPAD_* bits.
        private const val B = 0
        private const val Y = 1
        private const val SELECT = 2
        private const val START = 3
        private const val UP = 4
        private const val DOWN = 5
        private const val LEFT = 6
        private const val RIGHT = 7
        private const val A = 8
        private const val X = 9
        private const val L = 10
        private const val R = 11

        private val KEYS = mapOf(
            KeyEvent.KEYCODE_BUTTON_A to A,
            KeyEvent.KEYCODE_BUTTON_B to B,
            KeyEvent.KEYCODE_BUTTON_X to X,
            KeyEvent.KEYCODE_BUTTON_Y to Y,
            KeyEvent.KEYCODE_BUTTON_L1 to L,
            KeyEvent.KEYCODE_BUTTON_R1 to R,
            KeyEvent.KEYCODE_BUTTON_START to START,
            KeyEvent.KEYCODE_BUTTON_SELECT to SELECT,
            KeyEvent.KEYCODE_DPAD_UP to UP,
            KeyEvent.KEYCODE_DPAD_DOWN to DOWN,
            KeyEvent.KEYCODE_DPAD_LEFT to LEFT,
            KeyEvent.KEYCODE_DPAD_RIGHT to RIGHT,
        )
        private const val DPAD_BITS = (1 shl UP) or (1 shl DOWN) or (1 shl LEFT) or (1 shl RIGHT)

        init {
            System.loadLibrary("dsnes_emu")
        }

        @JvmStatic private external fun nativeStart(
            rom: String, saveDir: String, systemDir: String,
        ): Boolean

        @JvmStatic private external fun nativeStop()
        @JvmStatic private external fun nativePause(paused: Boolean)
        @JvmStatic private external fun nativeSetSurface(surface: android.view.Surface?)
        @JvmStatic private external fun nativeSetButtons(mask: Int)
        /** A finger on the picture: see [GamePicture]. */
        @JvmStatic private external fun nativeTouch(what: Int, x: Float, y: Float)
        @JvmStatic private external fun nativePlace(): Int
        /** Frames per shown frame: 1 to 3. */
        @JvmStatic private external fun nativeSetSpeed(speed: Int)
        @JvmStatic private external fun nativeSetRewind(on: Boolean)
        /** Offset from $7E0000 and value, in pairs. */
        @JvmStatic private external fun nativeSetCheats(codes: IntArray)
        @JvmStatic private external fun nativeSetMapFile(path: String)
        @JvmStatic private external fun nativeSetWideMaps(on: Boolean)
        @JvmStatic private external fun nativeSetWindowColors(inside: Int, letters: Int)
        @JvmStatic private external fun nativeSetAutosavePrefix(prefix: String)
        @JvmStatic private external fun nativeSetComforts(battle: Boolean, items: Boolean, saves: Boolean, run: Boolean, rudra: Boolean, text: Int, towns: Boolean, mantras: Boolean)

        /** Width of the picture with the maps in 16:9 (cpp/dsnes_emu.cpp). */
        private const val WIDE_WIDTH = 344
        @JvmStatic private external fun nativeSetStage(prefix: String, pictures: String, title: Boolean)
        @JvmStatic private external fun nativeHush(on: Boolean)
        @JvmStatic private external fun nativePlayGame()
        private const val REQUEST_EXPORT_SAVE = 4301
        private const val REQUEST_IMPORT_SAVE = 4302
        private const val REQUEST_EXPORT_ALL = 4303
        private const val REQUEST_AUTO_FOLDER = 4304
        private const val REQUEST_INSTALLS = 4305
        private const val REQUEST_CLOUD_NEW = 4306
        private const val REQUEST_CLOUD_OPEN = 4307

        /** Away for less than this, the cloud is not looked at again. */
        private const val AWAY_MS = 30_000L
        private const val CHEAT_PREFS = "cheats"
        private const val CHEATS_ON = "rudra"
        @JvmStatic private external fun nativeSetFastForwardVolume(percent: Int)
        /** Blocks until the emulation thread has written / read [path]. */
        @JvmStatic private external fun nativeSaveState(path: String): Boolean
        @JvmStatic private external fun nativeLoadState(path: String): Boolean
        @JvmStatic private external fun nativeReset(): Boolean
        /**
         * [state, fps, coreMs, frameWidth, frameHeight, audioOk, underruns];
         * state -1 = load failed.
         */
        @JvmStatic private external fun nativeStats(): FloatArray
    }

    private val main = Handler(Looper.getMainLooper())
    private var unlockBanner: RaUnlockBanner? = null
    private lateinit var picture: GamePicture
    private lateinit var menu: EmulatorMenu
    private var keyBits = 0
    private var padBits = 0

    /** Width of the core's frames in base pixels: 256, more with widescreen. */
    private var frameBaseW = 256
    private var root: ViewGroup? = null

    /** One screen, upright: game on top, then the panel. */
    private var portrait = false
    private var inlinePanel = false
    private lateinit var panelBox: FrameLayout

    /** The game's picture in the lower window, while the two screens have changed places. */
    private var below: GamePicture? = null
    private val playing get() = below ?: picture

    /** The panel is where the game was. */
    private var raised = false
    private var deal: CardDeal? = null
    private var dealing = false
    private var lastGame: Bitmap? = null
    private var lastPanel: Bitmap? = null

    /** Upright layout of a [w] x [h] window: see [PortraitLayout]. */
    private fun portraitLayout(w: Int, h: Int, v: View) = PortraitLayout.of(w, h, cutoutTop(v), panel = inlinePanel)

    private fun newPicture(context: Context) = GamePicture(context, ::nativeTouch, ::openSaves, { openMenu() }, ::changeMode, ::extraLabel, ::onExtra, ::padHeld).also { p ->
        dressPad(p)
        p.baseWidth = frameBaseW
        p.buttonOpacity = PictureMode(this).buttonOpacity
        p.diskOpacity = PictureMode(this).diskOpacity
        if (isRudra) p.colorExtra(WindowColors(this))
        p.surface.holder.addCallback(object : SurfaceHolder.Callback {
            override fun surfaceCreated(holder: SurfaceHolder) {
                if (playing === p) nativeSetSurface(holder.surface)
            }
            override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = surfaceCreated(holder)
            override fun surfaceDestroyed(holder: SurfaceHolder) {
                if (playing === p) nativeSetSurface(null)
            }
        })
    }

    private fun dressPad(p: GamePicture) {
        val device = DeviceOptions(this)
        p.padShown = device.screenPad
        p.shapePad(device.padSize, device.padOpacity)
        p.shortcutOpacity = if (device.padShortcut) device.shortcutOpacity else 0
    }

    /** The shortcut on the picture. */
    private fun changeMode() {
        if (start != null || stopped || dealing) return
        nativeTouch(GamePicture.FORGET, 0f, 0f)
        changePad { screenPad = !screenPad }
        tell(if (DeviceOptions(this).screenPad) text("emu_pad_on", "On-screen pad") else text("emu_pad_off", "Touch screen"))
    }

    private fun changePad(change: DeviceOptions.() -> Unit) {
        DeviceOptions(this).change()
        dressPad(picture)
        below?.let(::dressPad)
    }

    /** The pad on the screen. In the menus with buttons of ours, Start and Select are for them, as in a gamepad. */
    private fun padHeld(bits: Int) {
        val pressed = bits and padBits.inv()
        padBits = bits
        for (bit in listOf(START, SELECT)) {
            if (pressed and (1 shl bit) == 0 || start != null || stopped) continue
            playing.extraFor(select = bit == SELECT)?.let {
                padBits = 0
                pushButtons()
                return onExtra(it)
            }
        }
        if (bits == 0 || (start == null && !stopped)) pushButtons()
    }

    private fun swiped(up: Boolean) = (swipes || !up) && changeScreens(up)

    /** With one screen it is the way to the panel: always. */
    private val swipes get() = inlinePanel || DeviceOptions(this).swipeSwaps

    /**
     * The panel comes to the game's screen, dealt like a card, or goes back. With two screens
     * the game goes to the other one, and is still played there.
     */
    private fun changeScreens(up: Boolean): Boolean {
        val table = BottomScreenController.table
        if (dealing || up == raised || start != null || stopped || (!inlinePanel && table == null)) return false
        dealing = true
        nativeTouch(GamePicture.FORGET, 0f, 0f)
        playing.releasePad()
        CardDeal.shoot(playing) { game ->
            CardDeal.shoot(if (raised || inlinePanel) panelBox else table) { panel ->
                if (!isFinishing) dealCards(up, game ?: lastGame, panel ?: lastPanel)
            }
        }
        return true
    }

    private fun dealCards(up: Boolean, game: Bitmap?, panel: Bitmap?) {
        lastGame = game
        lastPanel = panel
        val table = BottomScreenController.table
        val here = CardDeal(this, if (up) game else panel, if (up) panel else game, up, up, besideGame)
        val there = table?.let { CardDeal(it.context, if (up) panel else game, if (up) game else panel, up, !up, GameStyle.NIGHT) }
        deal = here
        val fill = { FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT) }
        root?.addView(here, fill())
        if (there != null) table.addView(there, fill())
        // Under the cards, once they cover it all.
        here.post {
            placeScreens(up)
            // Each one waits for what comes to its own screen: a hidden panel never draws.
            val panelReady = { BottomScreenController.panelReady }
            val gameReady = { playing.surface.holder.surface.isValid }
            var left = if (there != null) 2 else 1
            val gone = {
                if (--left == 0) {
                    deal = null
                    dealing = false
                }
            }
            there?.run { there.leave(if (up) gameReady else panelReady, gone) }
            here.run { here.leave(if (up) panelReady else gameReady, gone) }
        }
    }

    /** From the panel, when it covers the game: what it has asked for is seen there. */
    fun showGame() {
        if (raised && inlinePanel) changeScreens(false)
    }

    private val besideGame get() = if (portrait && isRudra) GameStyle.NIGHT else Color.BLACK

    private fun placeScreens(up: Boolean) {
        if (inlinePanel) {
            raised = up
            CardDeal.show(picture, !up)
            CardDeal.show(panelBox, up || portrait)
        } else if (up) {
            val table = BottomScreenController.table ?: return
            nativeSetSurface(null)
            val game = newPicture(table.context).also { it.begin() }
            below = game
            panelBox.visibility = View.VISIBLE
            CardDeal.show(picture, false)
            raised = BottomScreenController.raise(panelBox, game, ::pictureBack)
            if (!raised) pictureBack()
        } else {
            nativeSetSurface(null)
            val game = below
            pictureBack()
            game?.let(BottomScreenController::lower)
        }
        root?.requestLayout()
    }

    private fun pictureBack() {
        below = null
        raised = false
        panelBox.visibility = View.GONE
        CardDeal.show(picture, true)
    }

    /** Height of the camera cutout at the top, if the picture would go under it. */
    private fun cutoutTop(v: View): Int =
        if (Build.VERSION.SDK_INT >= 28) v.rootWindowInsets?.displayCutout?.safeInsetTop ?: 0 else 0

    /** The user's button mapping, or the defaults. */
    private val keyMap: Map<Int, Int> by lazy {
        val b = intent.getBundleExtra(EXTRA_KEYS)
        val m = b?.keySet()?.mapNotNull { k -> k.toIntOrNull()?.let { it to b.getInt(k) } }?.toMap()
        if (m.isNullOrEmpty()) KEYS else m
    }
    private var axisBits = 0
    private var l2Down = false

    /** Speed fixed in the menu; R2 held (key or analog trigger) goes one step faster. */
    private val fixedSpeed get() = comforts.gameSpeed
    private var rewinding = false
    private var pictureId: String? = null
    private var isRudra = false

    /** The title screen's options; null once the game has started. */
    private var start: StartMenu? = null
    private lateinit var musicNote: TextView
    private lateinit var tutorial: Tutorial
    private lateinit var notice: TextView
    private val hideNotice = Runnable { notice.visibility = View.GONE }

    /** Lists and questions over the game, without the pause menu. */
    private lateinit var quick: MenuListPage

    /** The game waits for the player to choose something. */
    private val stopped get() = menu.isOpen || quick.isOpen || tutorial.isOpen

    /** What has just been done, where it cannot be missed. */
    private fun tell(message: String, long: Boolean = false) {
        main.removeCallbacks(hideNotice)
        notice.text = message
        notice.visibility = View.VISIBLE
        main.postDelayed(hideNotice, if (long) 3 * NOTICE_MS else NOTICE_MS)
    }

    private fun note(message: String) = TextView(this).apply {
        text = message
        setTextColor(Color.WHITE)
        background = GameStyle.box(context)
        typeface = GameStyle.font(context)
        textSize = 15f
        setPadding(28, 14, 28, 14)
        visibility = View.GONE
    }

    /** At the start of the game, once nothing else is happening. */
    private val showTutorial = object : Runnable {
        override fun run() {
            if (isFinishing) return
            val pages = tutorial.unseen(tutorialPages())
            if (pages.isEmpty()) return
            if (stateBusy || dealing || stopped || floating) {
                main.postDelayed(this, 500)
                return
            }
            stopGame()
            tutorial.open(pages)
            updateFast()
        }
    }

    private var recapTries = 0

    /** After loading a game that has not been played for a day, once nothing else is happening. */
    private val showRecap = object : Runnable {
        override fun run() {
            if (isFinishing || !isRudra || !comforts[Comforts.Kind.RECAP]) return
            if (start != null || stateBusy || dealing || stopped || floating) {
                main.postDelayed(this, 500)
                return
            }
            val recap = Recap.parse(EmuNative.nativeJournal(-1))
            if (recap == null || recap.rest < 0) {  // the notebook has not looked at the game yet, or knows no last time
                if (--recapTries > 0) main.postDelayed(this, 500)
                return
            }
            if (recap.rest < Recap.LONG_REST) return
            stopGame()
            openRecap(recap)
            updateFast()
        }
    }

    private fun openRecap(recap: Recap) {
        val words = SpannableStringBuilder()
        for ((heading, lines) in recap.paragraphs(::text)) {
            if (words.isNotEmpty()) words.append('\n')
            if (heading.isNotEmpty()) words.append("$heading: ", ForegroundColorSpan(GameStyle.GOLD), Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            if (lines.size > 1) words.append('\n')
            words.append(lines.joinToString("\n"))
        }
        val never = Tutorial.Never({ !comforts[Comforts.Kind.RECAP] }, { setComfort(Comforts.Kind.RECAP, !it) })
        tutorial.open(listOf(Tutorial.Page(words)), text("emu_recap_title", "Where was I?"), never, true)
    }

    private fun openTutorial() = tutorial.open(tutorialPages())

    /** Each with its name, which also has to be in [Tutorial.PAGES]. */
    private fun tutorialPages(): List<Tutorial.Page> {
        val inner = Gravity.CENTER_VERTICAL or Gravity.END
        val pad = DeviceOptions(this).screenPad
        return buildList {
            if (inlinePanel) {
                add(Tutorial.Page(text("emu_tutorial_swipe", "Swipe up along the right edge to see the game's panel: party, items, dialogue… Swipe down to come back to the game."), gravity = inner, name = "swipe"))
            } else if (BottomScreenController.table != null && swipes) {
                add(Tutorial.Page(text("emu_tutorial_swap", "Swipe up along the right edge to swap the two screens. Swipe down to put them back."), gravity = inner, name = "swap"))
            }
            if (PictureMode(this@EmulatorActivity).diskOpacity > 0) {
                add(Tutorial.Page(text("emu_tutorial_disk", "Press the {icon} button to save and load states."), Tutorial.Icon.DISK, Gravity.TOP or Gravity.START, "disk"))
            }
            if (!pad) add(Tutorial.Page(text("emu_tutorial_menu", "Press the {icon} button to open the game's menu, or hold it for the pause menu."), Tutorial.Icon.MENU, Gravity.BOTTOM or Gravity.START, "menu"))
            if (!pad) add(Tutorial.Page(text("emu_tutorial_touch", "Tap the place on the screen where you want your character to go, or choose what you want them to do. You can also use a gamepad."), name = "touch"))
            if (DeviceOptions(this@EmulatorActivity).padShortcut) {
                add(Tutorial.Page(text("emu_tutorial_shortcut", "The {icon} button changes between playing by touching the screen and with a pad drawn on it. You can take it away in Options → Controls."), Tutorial.Icon.GAMEPAD, Gravity.TOP or Gravity.START, "shortcut"))
            } else add(Tutorial.Page(text("emu_tutorial_mode", "You can play by touching the screen or with a pad drawn on it. Switch whenever you like in Options → Controls, both in the game's menu and in the pause menu."), name = "controls"))
            add(Tutorial.Page(text("emu_tutorial_cloud", "You can save your game in a cloud, such as Google Drive or OneDrive, and go on with it on another device: pause menu → Options → Saved games → Game in the cloud."), name = "cloud"))
            if (GamePicture.gamepadConnected()) {
                add(Tutorial.Page(text("emu_tutorial_pad", "With a gamepad: L2 opens the pause menu, holding R2 speeds the game up and holding L3 (the left stick) rewinds it."), name = "pad"))
            }
        }
    }

    /** From the options it goes back to them; at the start, to the game. */
    private fun tutorialClosed() {
        if (start == null && !stopped) goOn()
    }

    /** Gamepad input while the tutorial is open. */
    private fun tutorialKey(event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return true
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_LEFT -> tutorial.move(-1)
            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_RIGHT -> tutorial.move(1)
            KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER ->
                if (event.repeatCount == 0) tutorial.activate()
            KeyEvent.KEYCODE_BUTTON_L2 -> if (event.repeatCount == 0) toggleMenuFromL2()
            KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_BUTTON_START ->
                if (event.repeatCount == 0) tutorial.close()
        }
        return true
    }

    private var cheats: List<Cheat> = emptyList()
    private val cheatsOn = mutableSetOf<String>()
    private var r2Key = false
    private var r2Axis = false
    private var speed = 1

    private fun updateFast() {
        val held = (r2Key || r2Axis) && !stopped
        val fixed = if (start == null) fixedSpeed else 1  // the title and its music go as they are
        val next = if (held) minOf(fixed + 1, Comforts.MOST_SPEED) else fixed
        if (next != speed) {
            speed = next
            nativeSetSpeed(next)
        }
    }

    private fun setRewind(on: Boolean) {
        if (on == rewinding) return
        rewinding = on
        nativeSetRewind(on)
    }

    private fun loadCheats(rom: File) {
        isRudra = RudraRom.isRudra(rom.readBytes())
        if (!isRudra) return
        val spanish = text("emu_lang", "en") == "es"
        cheats = Cheats.parse(assets.open(Cheats.ASSET).bufferedReader().use { it.readText() }, spanish)
        cheatsOn += getSharedPreferences(CHEAT_PREFS, MODE_PRIVATE).getStringSet(CHEATS_ON, emptySet()).orEmpty()
    }

    private fun pushCheats() {
        val codes = Cheats.flatten(cheats.filter { it.id in cheatsOn })
        val (address, bytes) = Comforts.FAST_TEXT_CODE
        nativeSetCheats(if (isRudra && comforts.textSpeed != Comforts.TextSpeed.ORIGINAL) codes + address + bytes else codes)
    }

    private val comforts by lazy { Comforts(this) }

    fun hasComfort(kind: Comforts.Kind) = comforts[kind]

    fun setComfort(kind: Comforts.Kind, on: Boolean) {
        comforts[kind] = on
        applyComforts()
    }

    private fun applyComforts() {
        nativeSetComforts(
            isRudra && comforts[Comforts.Kind.AUTO_BATTLE],
            isRudra && comforts[Comforts.Kind.MORE_ITEMS],
            isRudra && comforts[Comforts.Kind.AUTOSAVE],
            isRudra && comforts[Comforts.Kind.RUN],
            isRudra,
            if (isRudra) comforts.textSpeed.ordinal else 0,
            comforts[Comforts.Kind.TOWN_MAP],
            isRudra && comforts[Comforts.Kind.MORE_MANTRAS],
        )
        pushCheats()
    }

    private fun openComforts() {
        val mode = PictureMode(this)
        val device = DeviceOptions(this)
        fun name(key: String, fallback: String, value: String? = null) = text(key, fallback) + value?.let { ": $it" }.orEmpty()
        fun rows(): List<Pair<MenuListPage.Item, () -> Unit>> = buildList {
            fun row(label: String, on: Boolean? = null, act: () -> Unit) =
                add((if (on == null) MenuListPage.Item(label) else MenuListPage.Item(label, on)) to act)
            row(name("emu_text_speed", "Speed of the dialogue", comforts.textSpeed.let { text(it.key, it.fallback) }), act = ::openTextSpeed)
            for (kind in Comforts.Kind.entries) row(text(kind.key, kind.fallback), comforts[kind]) { setComfort(kind, !comforts[kind]) }
            if (!inlinePanel && BottomScreenController.table != null) {
                row(name("emu_swipe_swaps", "Swipe to swap the two screens (only on this device)"), device.swipeSwaps) {
                    device.swipeSwaps = !device.swipeSwaps
                    EdgeSwipe.on = swipes
                }
            }
            row(name("emu_plain_swap", "Turn off the animation when the screens change"), mode.plainSwap) { mode.plainSwap = !mode.plainSwap }
            row(name("emu_swipe_zone", "Area to swipe between screens", mode.swipeZone.let { text(it.key, it.fallback) }), act = ::nextSwipeZone)
            row(name("emu_button_opacity", "Opacity of the ≡ button", "${mode.buttonOpacity} %"), act = ::nextButtonOpacity)
            row(name("emu_disk_opacity", "Opacity of the disk button", "${mode.diskOpacity} %"), act = ::nextDiskOpacity)
            row(name("emu_float", "Small window when going to another app"), mode.floats) { mode.floats = !mode.floats }
        }
        listPage().open(
            text("emu_menu_comforts", "Comforts"),
            text("emu_comforts_hint", "The original has none of these."),
            { rows().map { it.first } },
        ) { i -> rows()[i].second() }
    }

    private fun openTextSpeed() = listPage().open(
        text("emu_text_speed", "Speed of the dialogue"),
        text("emu_text_hint", "The game's own pauses stay, and it still waits for you to turn the page."),
        { Comforts.TextSpeed.entries.map { MenuListPage.Item(text(it.key, it.fallback), it == comforts.textSpeed) } },
    ) {
        comforts.textSpeed = Comforts.TextSpeed.entries[it]
        applyComforts()
    }

    private fun View.unlessGone() = takeIf { it.visibility != View.GONE }

    private fun listPage() = start?.page ?: if (menu.isOpen) menu.page else quick

    /** All that the port adds, in one place: the same from the first page and from the pause menu. */
    private fun openOptions() {
        val options = buildList {
            add(text("emu_menu_picture", "Picture") to ::openPictures)
            if (isRudra) add(text("emu_colors_title", "Colors of the windows") to { openColors() })
            add(text("emu_menu_controls", "Controls") to { openControls() })
            if (isRudra) add(text("emu_menu_comforts", "Comforts") to { openComforts() })
            if (cheats.isNotEmpty()) add(text("emu_menu_cheats", "Cheats") to { openCheats() })
            if (isRudra) add(text("emu_menu_savefile", "Saved games") to { openSaveFile() })
            if (isRudra) add(text("emu_tutorial_again", "See the tutorial") to { openTutorial() })
            add(text("emu_update_title", "Updates") to { openUpdates() })
            if (start != null) add(text("emu_start_settings", "App settings") to { leaveGame(MainActivity.TO_SETTINGS) })
        }
        listPage().open(text("emu_menu_options", "Options"), "", { options.map { MenuListPage.Item(it.first) } }) { options[it].second() }
    }

    /** One page for all of it: whether it looks by itself, and what there is to do now. */
    private fun openUpdates() {
        val new = Updates.release?.version
        Updates.onChange = { listPage().update() }
        listPage().open(
            if (new == null) text("emu_update_title", "Updates") else "${text("emu_update_new", "There is a new version")}: $new",
            {
                val news = Updates.news(this, text("emu_lang", "en"))?.let { (version, what) -> "${text("emu_update_news", "New in")} $version: $what\n\n" }
                news.orEmpty() + text("emu_update_hint", "It looks on GitHub when the game opens. Your saves are kept; Android asks you before installing.")
            },
            {
                listOf(
                    MenuListPage.Item(updateLabel()),
                    MenuListPage.Item(text("emu_update_auto", "Tell me about new versions"), Updates.auto(this)),
                )
            },
        ) { i ->
            when {
                i == 1 -> Updates.setAuto(this, !Updates.auto(this))
                Updates.release == null -> Updates.look(this)
                // The permission Android wants the first time: before the download, not after it.
                packageManager.canRequestPackageInstalls() -> installUpdate()
                else -> askFile(
                    Intent(android.provider.Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, android.net.Uri.parse("package:$packageName")),
                    REQUEST_INSTALLS,
                )
            }
        }
    }

    /** It closes the app: when playing, this moment is kept first. */
    private fun installUpdate() {
        if (start != null) return Updates.install(this)
        keepPlace { ok -> if (ok) Updates.install(this) else tell(text("emu_state_save_failed", "Could not save the state")) }
    }

    private fun updateLabel(): String {
        val version = Updates.release?.version.orEmpty()
        return when (Updates.state) {
            Updates.State.NOTHING -> text("emu_update_look", "Look now")
            Updates.State.LOOKING -> text("emu_update_looking", "Looking…")
            Updates.State.LATEST -> "${text("emu_update_latest", "You have the latest version")}: ${Updates.installed(this)}"
            Updates.State.FOUND -> "${text("emu_update_install", "Download and install")} $version"
            Updates.State.DOWNLOADING -> "${text("emu_update_downloading", "Downloading…")} ${Updates.percent} %"
            Updates.State.INSTALLING -> text("emu_update_installing", "Installing…")
            Updates.State.FAILED -> text("emu_update_failed", "It could not be done. Touch to try again")
        }
    }

    /**
     * The window opens on the first page, if nothing else is open there; once playing, a line says
     * where it is. The corner of the first page tells it always.
     */
    private fun lookForUpdates() = Updates.lookByItself(this) {
        val new = Updates.release?.version
        val gone = isFinishing || isDestroyed
        if (!gone && new != null) start?.showNew("${text("emu_update_new", "There is a new version")}: $new", ::openUpdates)
        val free = !gone && start != null && !stopped && start?.page?.isOpen != true
        if (free) openUpdates()
        if (!gone && start == null && !toldWhilePlaying) {
            toldWhilePlaying = true
            tell("${text("emu_update_new", "There is a new version")}: $new\n${text("emu_menu_options", "Options")} → ${text("emu_update_title", "Updates")}", long = true)
        }
        free
    }

    private var toldWhilePlaying = false

    /** Of the game's own windows. Each row shows how it will look. */
    private fun openColors() {
        val colors = WindowColors(this)
        listPage().open(
            text("emu_colors_title", "Colors of the windows"),
            text("emu_colors_hint", "For the dialogue, the menus and the battles of the game."),
            {
                val now = colors.inside.rgb to colors.letters.rgb
                listOf(
                    MenuListPage.Item("${text("emu_colors_inside", "Background")}: ${colors.inside.let { text(it.key, it.fallback) }}", sample = now),
                    MenuListPage.Item("${text("emu_colors_letters", "Letters")}: ${colors.letters.let { text(it.key, it.fallback) }}", sample = now),
                )
            },
        ) { if (it == 0) openInsideColors(colors) else openLetterColors(colors) }
    }

    private fun openInsideColors(colors: WindowColors) = listPage().open(
        text("emu_colors_inside", "Background"),
        "",
        { WindowColors.Inside.entries.map { MenuListPage.Item(text(it.key, it.fallback), it == colors.inside, sample = it.rgb to colors.letters.rgb) } },
    ) {
        colors.inside = WindowColors.Inside.entries[it]
        applyColors()
    }

    private fun openLetterColors(colors: WindowColors) = listPage().open(
        text("emu_colors_letters", "Letters"),
        "",
        { WindowColors.Letters.entries.map { MenuListPage.Item(text(it.key, it.fallback), it == colors.letters, sample = colors.inside.rgb to it.rgb) } },
    ) {
        colors.letters = WindowColors.Letters.entries[it]
        applyColors()
    }

    private fun applyColors() {
        val colors = WindowColors(this)
        nativeSetWindowColors(colors.insideCode, colors.lettersCode)
        picture.colorExtra(colors)
        below?.colorExtra(colors)
    }

    private fun openCheats() = listPage().open(
        text("emu_menu_cheats", "Cheats"),
        text("emu_cheats_hint", "They change the running game: save a state first."),
        { cheats.map { MenuListPage.Item(it.name, it.id in cheatsOn) } },
    ) { i ->
        val id = cheats[i].id
        if (!cheatsOn.remove(id)) cheatsOn += id
        getSharedPreferences(CHEAT_PREFS, MODE_PRIVATE).edit().putStringSet(CHEATS_ON, cheatsOn.toSet()).apply()
        pushCheats()
    }

    private fun openPictures() {
        val modes = if (ShaderNative.nativeAvailable()) ShaderStore.modes(this) else emptyList()
        // Upright, the picture already fills the width: 16:9 would only make it smaller.
        val wide = if (isRudra && !portrait) 2 else 0
        listPage().open(
            text("emu_menu_picture", "Picture"),
            text("emu_picture_hint", "The heavier ones may slow the game down."),
            {
                // The screen's shape first, then the version of the picture: the original is always there.
                (if (wide == 0) emptyList() else listOf(
                    MenuListPage.Item(text("emu_picture_square", "Screen: original 4:3"), !PictureMode(this).wideMaps),
                    MenuListPage.Item(text("emu_picture_wide", "Screen: maps in 16:9"), PictureMode(this).wideMaps),
                )) +
                    modes.map { MenuListPage.Item(pictureLabel(it), it.id == pictureId) }
            },
        ) { i ->
            if (i < wide) setWideMaps(i == 1) else setPicture(modes[i - wide].id)
        }
    }

    private fun nextSwipeZone() {
        val mode = PictureMode(this)
        mode.swipeZone = SwipeZone.entries.let { it[(mode.swipeZone.ordinal + 1) % it.size] }
        EdgeSwipe.zone = mode.swipeZone
    }

    private fun nextButtonOpacity() {
        val mode = PictureMode(this)
        mode.buttonOpacity = PictureMode.OPACITIES.let { it[(it.indexOf(mode.buttonOpacity) + 1) % it.size] }
        picture.buttonOpacity = mode.buttonOpacity
        below?.buttonOpacity = mode.buttonOpacity
    }

    private fun nextDiskOpacity() {
        val mode = PictureMode(this)
        mode.diskOpacity = (listOf(0) + PictureMode.OPACITIES).let { it[(it.indexOf(mode.diskOpacity) + 1) % it.size] }
        picture.diskOpacity = mode.diskOpacity
        below?.diskOpacity = mode.diskOpacity
    }

    private fun setWideMaps(on: Boolean) {
        PictureMode(this).wideMaps = on
        applyWideMaps()
    }

    private fun applyWideMaps() {
        val on = isRudra && !portrait && PictureMode(this).wideMaps
        nativeSetWideMaps(on)
        setBaseWidth(if (on) WIDE_WIDTH else 256)
    }

    private fun setBaseWidth(width: Int) {
        frameBaseW = width
        picture.baseWidth = width
        below?.baseWidth = width
    }

    private fun pictureLabel(mode: ShaderStore.Companion.Mode): String {
        val group = when (mode.group) {
            "light" -> return text("emu_picture_light", "Retouched version: light and outlines")
            "pixel" -> text("emu_picture_pixel", "HD pixel")
            "crt" -> text("emu_picture_crt", "CRT TV")
            "smooth" -> text("emu_picture_smooth", "HD smoothing")
            "lcd" -> text("emu_picture_lcd", "Handheld LCD")
            "own" -> text("emu_picture_own", "Yours")
            else -> return text("emu_picture_none", "Original")
        }
        return "$group · ${mode.name}"
    }

    private fun setPicture(id: String?) {
        if (id == pictureId) return
        val path = ShaderStore.resolve(this, id)
        if (id != null && path == null) return
        val takesOver = (pictureId == null) != (id == null)
        pictureId = id
        PictureMode(this).choose(id)
        intent.putExtra(EXTRA_SHADER_ID, id).putExtra(EXTRA_SHADER, path)  // for a restart in another language
        ShaderNative.setPreset(path)
        // Between a shader and none, another renderer draws the window: it needs a new surface.
        if (takesOver) {
            val surface = playing.surface
            surface.visibility = View.GONE
            surface.post { surface.visibility = View.VISIBLE }
        }
    }

    private fun playIn(language: RudraRom.Language, file: File) {
        if (file.path == intent.getStringExtra(EXTRA_ROM) || stateBusy) return
        RudraVersions(this).remember(language)
        startAgain(file)
    }

    /** English, Español and 日本語, those that are ready: the first screen's own choice. */
    private fun languageChoice(): List<StartMenu.Language> {
        val current = File(intent.getStringExtra(EXTRA_ROM) ?: return emptyList())
        val ready = RudraVersions(this).available(current)
        return listOf(RudraRom.Language.EN, RudraRom.Language.ES, RudraRom.Language.JA).mapNotNull { language ->
            ready[language]?.let { file -> StartMenu.Language(language.label, file == current) { playIn(language, file) } }
        }
    }

    /** Closes the game, does [between] once it has written its files, and starts it with [rom]. */
    private fun startAgain(rom: File, between: () -> Unit = {}) {
        val next = Intent(intent).putExtra(EXTRA_ROM, rom.absolutePath)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val app = applicationContext
        val options = android.app.ActivityOptions.makeBasic()
            .setLaunchDisplayId(BottomScreenController.gameDisplayId(this)).toBundle()
        closeRunning {
            between()
            app.startActivity(next, options)
        }
    }

    // ---- the game's own save, in and out ----

    private fun saveFile() = File(filesDir, "emu/saves/$stateName.srm")
    private fun say(key: String, fallback: String) = Toast.makeText(this, text(key, fallback), Toast.LENGTH_LONG).show()

    /** The only place where saves come in and go out. */
    private fun openSaveFile() = listPage().open(
        text("emu_menu_savefile", "Saved games"),
        text("emu_savefile_hint", "Import takes a copy of this port (.rudras) or the save of another emulator (.srm, .sav) in the same language."),
        {
            listOf(
                MenuListPage.Item(text("emu_savefile_import", "Import")),
                MenuListPage.Item(text("emu_backup_export", "Export everything (.rudras)")),
                MenuListPage.Item(text("emu_savefile_export", "Export for other emulators (.srm)")),
                MenuListPage.Item("${text("emu_backup_auto", "Automatic copy")}: ${DsnesBackup.autoLabel(this) ?: text("emu_backup_off", "no")}"),
                MenuListPage.Item("${text("emu_cloud_title", "Game in the cloud")}: ${if (Cloud.isOn(this)) cloudName() else text("emu_backup_off", "no")}"),
            )
        },
    ) { i ->
        when (i) {
            0 -> chooseImport()
            // With this moment too, when playing.
            1 -> if (start != null) askExport(DsnesBackup.exportName(), REQUEST_EXPORT_ALL)
            else keepPlace { askExport(DsnesBackup.exportName(), REQUEST_EXPORT_ALL) }
            2 -> {
                val save = saveFile()
                if (!save.exists() || SaveFile.problem(save.readBytes()) != null) say("emu_savefile_none", "There is no save yet: save first inside the game.")
                else askExport(save.name, REQUEST_EXPORT_SAVE)
            }
            4 -> openCloud()
            else -> if (DsnesBackup.autoLabel(this) != null) DsnesBackup.autoOff(this) else askFile(
                Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                ),
                REQUEST_AUTO_FOLDER,
            )
        }
    }

    private fun askExport(name: String, request: Int) = askFile(
        Intent(Intent.ACTION_CREATE_DOCUMENT).putExtra(Intent.EXTRA_TITLE, name)
            .addCategory(Intent.CATEGORY_OPENABLE).setType("application/octet-stream"),
        request,
    )

    private fun askFile(intent: Intent, request: Int) = try {
        @Suppress("DEPRECATION")
        startActivityForResult(intent, request)
    } catch (_: android.content.ActivityNotFoundException) {
        say("emu_savefile_failed", "Could not open or write the file.")
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQUEST_INSTALLS) {
            if (packageManager.canRequestPackageInstalls()) installUpdate()
            return
        }
        val uri = data?.data?.takeIf { resultCode == RESULT_OK } ?: return
        try {
            when (requestCode) {
                REQUEST_EXPORT_SAVE -> {
                    val bytes = saveFile().readBytes()
                    (contentResolver.openOutputStream(uri, "wt") ?: throw java.io.IOException()).use { it.write(bytes) }
                    say("emu_savefile_exported", "Exported.")
                }
                REQUEST_EXPORT_ALL -> DsnesBackup.export(applicationContext, uri) { ok ->
                    if (ok) say("emu_savefile_exported", "Exported.") else say("emu_savefile_failed", "Could not open or write the file.")
                }
                REQUEST_AUTO_FOLDER -> {
                    DsnesBackup.autoOn(applicationContext, uri)
                    listPage().update()
                }
                REQUEST_CLOUD_NEW, REQUEST_CLOUD_OPEN -> {
                    inform(text("emu_cloud_looking", "Looking at the cloud…"))
                    Cloud.use(this, uri) { answer ->
                        if (isDestroyed) return@use
                        listPage().close()  // the one to turn it on, or the one that was there
                        openCloud((answer as? Cloud.Answer.Failed)?.let { cloudProblem(it.why) })
                        if (answer !is Cloud.Answer.Failed) showCloud(answer, asked = true)
                    }
                }
                REQUEST_IMPORT_SAVE -> {
                    val bytes = (contentResolver.openInputStream(uri) ?: throw java.io.IOException()).use(SaveFile::read)
                    if (DsnesBackup.isBackup(bytes)) openBackup(DsnesBackup.read(this, uri)) else askImport(SaveFile.of(bytes))
                }
            }
        } catch (e: Exception) {
            android.util.Log.w("Rudras", "save file: ${e.javaClass.simpleName}")
            say("emu_savefile_failed", "Could not open or write the file.")
        }
    }

    /** Why the chosen file will not do, and choosing another. */
    private fun refuse(key: String, fallback: String) = listPage().open(
        text("emu_menu_savefile", "Saved games"),
        text(key, fallback),
        { listOf(MenuListPage.Item(text("emu_savefile_import", "Import"))) },
    ) { chooseImport() }

    private fun chooseImport() =
        askFile(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), REQUEST_IMPORT_SAVE)

    private fun askImport(bytes: ByteArray) {
        when (SaveFile.problem(bytes)) {
            SaveFile.Problem.NOT_A_SAVE -> return refuse("emu_savefile_wrong", "That is not a saved game. A copy of this port (.rudras) or the .srm or .sav of another emulator will do, but not its save states.")
            SaveFile.Problem.THE_GAME -> return refuse("emu_savefile_rom", "That is the game, not the saved game. Look for the .srm file with the same name.")
            SaveFile.Problem.EMPTY -> return refuse("emu_savefile_empty", "That file has no saved game in it.")
            null -> Unit
        }
        val rom = File(intent.getStringExtra(EXTRA_ROM) ?: return)
        val save = saveFile()
        listPage().open(
            text("emu_savefile_replace", "Replace your saves with those of the file?"),
            text("emu_savefile_replace_hint", "The game starts again. Export what you have first if you want to keep it. The file must be of the same language."),
            {
                listOf(
                    MenuListPage.Item(text("emu_savefile_no", "No, leave it as it is"), null),
                    MenuListPage.Item(text("emu_savefile_yes", "Yes, replace"), null),
                )
            },
        ) { i ->
            if (i == 0 || stateBusy) {
                listPage().close()
            } else {
                startAgain(rom) {
                    try {
                        SaveFile.replace(save, bytes)
                    } catch (_: java.io.IOException) {
                        say("emu_savefile_failed", "Could not open or write the file.")
                    }
                }
            }
        }
    }

    // ---- the game in the cloud ----

    /** The first page covers the notices of the game. */
    private fun inform(message: String) = if (start == null) tell(message) else Toast.makeText(this, message, Toast.LENGTH_LONG).show()

    private fun cloudName() = Cloud.service(this) ?: text("emu_cloud_here", "only on this device")

    /** [problem]: why the chosen file will not do. */
    private fun openCloud(problem: String? = null) {
        val title = text("emu_cloud_title", "Game in the cloud")
        val before = text("emu_cloud_before", "Earlier games")
        if (!Cloud.isOn(this)) {
            return listPage().open(
                title,
                problem ?: text("emu_cloud_hint", "To go on where you left off on another device. Android lets you choose where: Google Drive, OneDrive or any other you have installed."),
                {
                    listOfNotNull(
                        text("emu_cloud_new", "Create my game in the cloud"),
                        text("emu_cloud_open", "Use the one I created on another device"),
                        before.takeIf { Cloud.hasPrevious(this) },
                    ).map { MenuListPage.Item(it) }
                },
            ) { if (it == 2) openPrevious() else withThisMoment { chooseCloud(new = it == 0) } }
        }
        listPage().open(
            title,
            ::cloudNews,
            {
                listOf(
                    MenuListPage.Item(text("emu_cloud_sync", "Synchronize now")),
                    MenuListPage.Item(text("emu_cloud_auto", "When opening and leaving the game"), Cloud.auto(this)),
                    MenuListPage.Item(before),
                    MenuListPage.Item(text("emu_cloud_stop", "Stop using the cloud")),
                )
            },
        ) { i ->
            when (i) {
                0 -> if (!Cloud.busy) withThisMoment {
                    Cloud.sync(this) { if (!isDestroyed) showCloud(it, asked = true) }
                    listPage().update()
                }
                1 -> Cloud.setAuto(this, !Cloud.auto(this))
                2 -> openPrevious()
                else -> {
                    Cloud.stop(this)
                    listPage().close()
                    openCloud()
                }
            }
        }
    }

    /** What is being played goes too, not only what was saved before. */
    private fun withThisMoment(then: () -> Unit) = if (start != null) then() else keepPlace { ok ->
        if (ok) then() else inform(text("emu_state_save_failed", "Could not save the state"))
    }

    private fun chooseCloud(new: Boolean) {
        val intent = if (new) Intent(Intent.ACTION_CREATE_DOCUMENT).putExtra(Intent.EXTRA_TITLE, "Rudras-nube.rudras").setType("application/octet-stream")
        else Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*")
        intent.addCategory(Intent.CATEGORY_OPENABLE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
        )
        askFile(intent, if (new) REQUEST_CLOUD_NEW else REQUEST_CLOUD_OPEN)
    }

    private fun cloudNews(): String {
        val now = Cloud.last(this)?.let { (device, time) -> "${text("emu_cloud_last", "Last one")}: $device, ${day(time)}" }
        val how = when {
            Cloud.busy -> text("emu_cloud_looking", "Looking at the cloud…")
            Cloud.failed != null -> cloudProblem(Cloud.failed!!)
            else -> null
        }
        return listOfNotNull(cloudName().replaceFirstChar { it.uppercase() }, now, how).joinToString("\n")
    }

    private fun cloudProblem(why: Cloud.Why) = when (why) {
        Cloud.Why.NO_ANSWER -> text("emu_cloud_no_answer", "The cloud does not answer. Is there internet?")
        Cloud.Why.NO_PERMISSION -> text("emu_cloud_no_permission", "There is no permission to use that file. Choose it again, or try another service.")
        Cloud.Why.NOT_OURS -> text("emu_cloud_not_ours", "That file is not a game of this port.")
        Cloud.Why.NEWER -> text("emu_cloud_newer", "That game is from a newer version. Update the app on this device.")
    }

    private fun day(time: Long): String =
        java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT).format(java.util.Date(time))

    private fun card(copy: CloudCopy, title: String = copy.device) = copy.moment.party.let { party ->
        GameCard.What(
            title, day(copy.time), party.map { it.look },
            party.firstOrNull()?.let { "${it.name}, ${text("emu_cloud_level", "level")} ${it.level}".removePrefix(", ") }.orEmpty(),
            copy.moment.place,
        )
    }

    /** The copy the player has said no to for now: it is not offered again by itself. */
    private var declined: String? = null

    /** Tells or asks what the cloud has answered. [asked]: by the player, who waits for something. */
    private fun showCloud(answer: Cloud.Answer, asked: Boolean) {
        listPage().update()
        when (answer) {
            is Cloud.Answer.Fine -> if (asked) inform(if (answer.sent) text("emu_cloud_sent", "Game saved in the cloud") else text("emu_cloud_same", "It is up to date"))
            is Cloud.Answer.Failed -> if (asked) inform(cloudProblem(answer.why))
            is Cloud.Answer.Offer -> if (asked || declined != answer.there.lineage[0]) offerCloud(answer.there)
            is Cloud.Answer.Ask -> if (asked || declined != answer.there.lineage[0]) askCloud(answer.here, answer.there)
        }
    }

    private fun cloudPage(): MenuListPage {
        if (start == null && !stopped) {
            stopGame()
            updateFast()
        }
        return listPage()
    }

    private fun offerCloud(there: CloudCopy) {
        val page = cloudPage()
        declined = there.lineage[0]
        page.open(
            text("emu_cloud_offer", "Go on where you left off"),
            { text("emu_cloud_offer_hint", "There is a more recent game in the cloud.") },
            { listOf(MenuListPage.Item(text("emu_cloud_take", "Go on with this one")), MenuListPage.Item(text("emu_cloud_not_now", "Not now"))) },
            about = card(there),
        ) { if (it == 0) takeGame(there, fromCloud = true) else page.close() }
    }

    private fun askCloud(here: CloudCopy, there: CloudCopy) {
        val page = cloudPage()
        declined = there.lineage[0]
        page.open(
            text("emu_cloud_both", "You have played on both"),
            { text("emu_cloud_both_hint", "Which one do you go on with? The other is not deleted: it stays in \"Earlier games\" on this device.") },
            {
                listOf(
                    MenuListPage.Item("", card = card(here, text("emu_cloud_this", "This device"))),
                    MenuListPage.Item("", card = card(there)),
                )
            },
        ) {
            if (it == 1) {
                takeGame(there, fromCloud = true)
            } else if (!Cloud.busy) {
                page.close()
                inform(text("emu_cloud_looking", "Looking at the cloud…"))
                Cloud.keepMine(this, there) { answer -> if (!isDestroyed) showCloud(answer, asked = true) }
            }
        }
    }

    private fun openPrevious() = Cloud.previous(this) { all ->
        if (isDestroyed) return@previous
        val title = text("emu_cloud_before", "Earlier games")
        listPage().open(
            title,
            if (all.isEmpty()) text("emu_cloud_before_none", "There are none yet.")
            else text("emu_cloud_before_hint", "The last ones that were replaced on this device. Touch one to go back to it."),
            { all.map { MenuListPage.Item("", card = card(it)) } },
        ) { i ->
            listPage().open(
                text("emu_cloud_back", "Go back to this one?"),
                { text("emu_cloud_back_hint", "The one you have now stays in \"Earlier games\". The app starts again.") },
                { listOf(MenuListPage.Item(text("emu_savefile_no", "No, leave it as it is")), MenuListPage.Item(text("emu_cloud_back_yes", "Yes, go back to it"))) },
                about = card(all[i]),
            ) { if (it == 0) listPage().close() else takeGame(all[i], fromCloud = false) }
        }
    }

    private fun takeGame(copy: CloudCopy, fromCloud: Boolean) {
        if (stateBusy) return
        leaving = true  // what is on screen now must not become the last thing saved
        val app = applicationContext
        val problem = text("emu_savefile_failed", "Could not open or write the file.")
        closeRunning { Cloud.take(app, copy, fromCloud) { Toast.makeText(app, problem, Toast.LENGTH_LONG).show() } }
    }

    // While the first page looks at the cloud, playing waits for it, unless the player says no.
    private var lookingAtCloud = false
    private var afterLooking: (() -> Unit)? = null

    private fun lookAtCloud() {
        if (!Cloud.isOn(this) || !Cloud.auto(this)) return
        lookingAtCloud = true
        Cloud.sync(this) { answer ->
            lookingAtCloud = false
            if (isDestroyed || isFinishing) return@sync
            val then = afterLooking
            afterLooking = null
            if (then != null) {
                start?.page?.closeAll()
                if (answer is Cloud.Answer.Fine || answer is Cloud.Answer.Failed) return@sync then()
            }
            showCloud(answer, asked = false)
        }
    }

    private fun onceLooked(then: () -> Unit) {
        val page = start?.page
        if (!lookingAtCloud || page == null) return then()
        afterLooking = then
        page.onLeave = { afterLooking = null }
        page.open(
            text("emu_cloud_title", "Game in the cloud"),
            text("emu_cloud_wait", "Looking for a more recent game in the cloud…"),
            { listOf(MenuListPage.Item(text("emu_cloud_no_wait", "Play without waiting"))) },
        ) {
            afterLooking = null
            page.closeAll()
            then()
        }
    }

    /** For the cards: who is in the party, and where. */
    private val momentTick = object : Runnable {
        override fun run() {
            if (start == null && !stopped) moment()?.let { Cloud.playing(this@EmulatorActivity, language?.code.orEmpty(), it) }
            main.postDelayed(this, 2000)
        }
    }

    private fun moment(): Moment? {
        val people = EmuNative.nativeBattle().lineSequence().map { it.split('\t') }.filter { it.size == 5 && it[0] == "c" }
        val party = people.mapNotNull { (_, slot, name, _, look) ->
            val level = EmuNative.nativeReadWram(0xC05 + 0x80 * (slot.toIntOrNull() ?: return@mapNotNull null), 1)?.firstOrNull() ?: return@mapNotNull null
            Fellow(name, look.toIntOrNull() ?: -1, level.toInt())
        }.toList()
        if (party.isEmpty()) return null
        val where = EmuNative.nativeJournal(-1).lineSequence().map { it.split('\t') }.firstOrNull { it[0] == "w" && it.size == 4 }
        return Moment(party, where?.drop(2)?.filter { it.isNotEmpty() }?.joinToString(" · ").orEmpty())
    }

    /** Those of earlier versions could have a password. */
    private fun openBackup(file: ByteArray) {
        if (!DsnesBackup.isEncrypted(file)) return askRestore(DsnesBackup.entries(DsnesBackup.open(file, null)))
        val field = android.widget.EditText(this).apply {
            inputType = android.text.InputType.TYPE_CLASS_TEXT or android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD
        }
        android.app.AlertDialog.Builder(this)
            .setTitle(text("emu_backup_password", "This copy has a password"))
            .setView(field)
            .setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(android.R.string.ok) { _, _ ->
                try {
                    askRestore(DsnesBackup.entries(DsnesBackup.open(file, field.text.toString())))
                } catch (e: DsnesBackup.BackupError) {
                    if (e.code == "corrupt") say("emu_savefile_failed", "Could not open or write the file.") else openBackup(file)
                }
            }
            .show()
    }

    private fun askRestore(entries: Map<String, ByteArray>) {
        val made = java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.MEDIUM, java.text.DateFormat.SHORT)
            .format(java.util.Date(DsnesBackup.manifest(entries).optLong("created")))
        listPage().open(
            text("emu_backup_title", "Restore this backup?"),
            "$made\n${text("emu_backup_hint", "Your saves, states and settings are replaced with its own, and the app starts again.")}",
            {
                listOf(
                    MenuListPage.Item(text("emu_savefile_no", "No, leave it as it is"), null),
                    MenuListPage.Item(text("emu_backup_yes", "Yes, restore"), null),
                )
            },
        ) { i ->
            if (i == 0 || stateBusy) {
                listPage().close()
            } else {
                val app = applicationContext
                closeRunning {
                    DsnesBackup.applyAndRestart(app, entries) {
                        Toast.makeText(app, text("emu_savefile_failed", "Could not open or write the file."), Toast.LENGTH_LONG).show()
                    }
                }
            }
        }
    }

    private var menuHat = 0
    private var stateBusy = false
    private var lastMenuToggle = 0L
    private var statesDir: File? = null
    private var stateName = "game"

    private fun text(key: String, fallback: String) =
        texts?.getString(key)?.takeIf { it.isNotBlank() } ?: fallback

    /** Language of the ROM being played, when it is one of this game's. */
    private val language by lazy {
        intent.getStringExtra(EXTRA_ROM)?.let(::File)?.takeIf { it.exists() }?.let { RudraRom.languageOf(RudraRom.withoutCopierHeader(it.readBytes())) }
    }

    /** The menus' texts: in the game's language when the player wants so and there are. */
    private val texts by lazy {
        intent.getBundleExtra(EXTRA_TEXTS)?.let { all -> language?.let { all.getBundle(it.code) } ?: all }
    }

    private val placeTick = object : Runnable {
        override fun run() {
            val seen = nativePlace()
            playing.place = seen and 15
            playing.extraMenu = seen shr 4
            main.postDelayed(this, 100)
        }
    }

    private val statsTick = object : Runnable {
        override fun run() {
            val s = nativeStats()
            when (s[0].toInt()) {
                -1 -> {
                    val text = intent.getStringExtra(EXTRA_ERROR_TEXT)
                    if (!text.isNullOrBlank()) Toast.makeText(this@EmulatorActivity, text, Toast.LENGTH_LONG).show()
                    finish()
                    return
                }
                1 -> {
                    // Widescreen frames (256 + 2 * extra, never 512 hires):
                    // lay the picture out wider.
                    val fw = s[3].toInt()
                    val base = if (fw in 257..511) fw else 256
                    if (base != frameBaseW) setBaseWidth(base)
                }
            }
            bringPanelToAsk()
            main.postDelayed(this, 500)
        }
    }

    private var asked = false

    /** With one screen the panel is out of sight: it comes by itself, once, when it has something to ask. */
    private fun bringPanelToAsk() {
        if (!isRudra || !inlinePanel || portrait) return
        if (!EmuNative.nativeAsks()) asked = false
        else if (!asked && !raised && !stateBusy && !floating && changeScreens(true)) asked = true
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        running = this
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // Also beside the camera: without it, a finger there would touch nothing.
        if (Build.VERSION.SDK_INT >= 28) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= 30) {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                } else {
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
        }
        EdgeSwipe.zone = PictureMode(this).swipeZone
        EdgeSwipe.on = swipes

        pictureId = intent.getStringExtra(EXTRA_SHADER_ID)
        ShaderNative.setPreset(intent.getStringExtra(EXTRA_SHADER))  // before the surface exists
        ShaderNative.bottomEnabled = intent.getBooleanExtra(EXTRA_SHADER_BOTTOM, true)
        picture = newPicture(this)
        nativeSetFastForwardVolume(intent.getIntExtra(EXTRA_FF_VOLUME, 100))
        portrait = intent.getStringExtra(EXTRA_PHONE_LAYOUT) == "portrait"
        inlinePanel = intent.getStringExtra(EXTRA_PHONE_LAYOUT) != null && intent.getBooleanExtra(EXTRA_INLINE_PANEL, false)
        when (intent.getStringExtra(EXTRA_PHONE_LAYOUT)) {
            "portrait" -> requestedOrientation = android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
            "landscape" -> requestedOrientation = android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        }
        panelBox = FrameLayout(this)
        val root = object : FrameLayout(this) {
            private val swipe = EdgeSwipe(this, { y -> raised || (panelBox.visibility == View.VISIBLE && y >= panelBox.top) }, ::swiped)

            override fun onInterceptTouchEvent(ev: MotionEvent) = swipe.follow(ev)

            @SuppressLint("ClickableViewAccessibility")
            override fun onTouchEvent(event: MotionEvent): Boolean {
                swipe.follow(event)
                return true
            }

            /** Tops and bottoms of the picture and of the panel. */
            private fun areas(w: Int, h: Int): PortraitLayout {
                val l = if (portrait && !floating) portraitLayout(w, h, this) else PortraitLayout(0, h, 0, h)
                return if (raised) l.copy(panelTop = 0, panelBottom = h) else l
            }

            // They are measured at the size of their areas: the panel's FlutterView lays out
            // its surface from its measured size.
            override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
                super.onMeasure(widthMeasureSpec, heightMeasureSpec)
                val w = measuredWidth
                val h = measuredHeight
                val r = areas(w, h)
                val exact = { v: Int -> MeasureSpec.makeMeasureSpec(maxOf(v, 0), MeasureSpec.EXACTLY) }
                picture.measure(exact(w), exact(r.gameBottom - r.gameTop))
                panelBox.measure(exact(w), exact(r.panelBottom - r.panelTop))
                if (portrait) start?.let {
                    it.area = r.gameTop to r.gameBottom
                    it.measure(exact(w), exact(h))
                }
            }

            override fun onLayout(changed: Boolean, l: Int, t: Int, r: Int, b: Int) {
                val w = r - l
                val fullH = b - t
                val areas = areas(w, fullH)
                picture.layout(0, areas.gameTop, w, areas.gameBottom)
                panelBox.layout(0, areas.panelTop, w, areas.panelBottom)
                // What is closed has not been measured: laid out now, it would never show its new rows.
                menu.unlessGone()?.layout(0, 0, w, fullH)
                start?.unlessGone()?.layout(0, 0, w, fullH)
                musicNote.unlessGone()?.layout((w - musicNote.measuredWidth) / 2, 0, (w + musicNote.measuredWidth) / 2, musicNote.measuredHeight)
                quick.unlessGone()?.layout(0, 0, w, fullH)
                notice.unlessGone()?.layout((w - notice.measuredWidth) / 2, areas.gameTop + notice.measuredHeight / 2, (w + notice.measuredWidth) / 2, areas.gameTop + notice.measuredHeight * 3 / 2)
                tutorial.unlessGone()?.layout(0, 0, w, fullH)
                deal?.layout(0, 0, w, fullH)
                EdgeSwipe.reserve(this, on = !portrait && swipes && (inlinePanel || BottomScreenController.table != null))
            }
        }
        // Upright, what the picture leaves free is part of the look; on its side it frames the game.
        root.setBackgroundColor(besideGame)
        this.root = root
        root.addView(picture, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        if (!portrait || !inlinePanel) panelBox.visibility = View.GONE
        root.addView(panelBox, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        val romFile = intent.getStringExtra(EXTRA_ROM)?.let(::File)?.takeIf { it.exists() }
        romFile?.let(::loadCheats)
        val languages = romFile?.let { RudraVersions(this).available(it).size } ?: 0
        language?.code.let {
            BottomScreenController.gameLanguage = it
            RudraVersions(this).playing = it
        }
        menu = EmulatorMenu(
            this,
            texts,
            hidden = buildSet {
                if (GUIDE_URL.isEmpty()) add(EmulatorMenu.Action.GUIDE)
            },
            speedLabel = { "X$fixedSpeed" },
            onAction = ::onMenuAction,
        )
        root.addView(menu, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        quick = MenuListPage(this).apply { onLeave = ::goOn }
        root.addView(quick, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        notice = note("").apply {
            setTextColor(GameStyle.GOLD)
            textSize = 20f
        }
        musicNote = note(text("emu_music_note", "♪ Playing the soundtrack. The game is waiting."))
        for (v in listOf(musicNote, notice)) {
            root.addView(v, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        if (isRudra) {
            CoverArt.forgetOld(this)
            start = StartMenu(this, buildList {
                if (canGoOn(rom = romFile)) add(text("emu_start_continue", "Continue") to { onceLooked(::goOnFromLast) })
                if (canLoad() || isRudra) add(text("emu_start_load", "Load") to { onceLooked(::openLoad) })
                add(text("emu_start_new", "New game") to { onceLooked(::leaveTitle) })
                add(text("emu_menu_options", "Options") to ::openOptions)
            }, if (languages > 1) languageChoice() else emptyList(), text("emu_start_heading", "El Tesoro de los Rudras"),
                portrait, CoverArt.drawn(this)).also {
                root.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            }
            main.post(stageTick)
            main.post(momentTick)
            lookAtCloud()
            main.post { if (!isFinishing) lookForUpdates() }  // once all is in its place
        } else {
            picture.begin()
        }
        tutorial = Tutorial(this, ::text, ::tutorialClosed)
        root.addView(tutorial, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        setContentView(root)
        unlockBanner = RaUnlockBanner(this).also { banner ->
            RaNative.eventListener = { event ->
                when (event.type) {
                    RaEvent.UNLOCK -> banner.show(event)
                    RaEvent.WARNING -> main.post { showRaWarning(event.description) }
                    else -> Unit
                }
            }
        }
        hideSystemBars()
        registerBackGesture()

        val rom = intent.getStringExtra(EXTRA_ROM)
        if (rom == null) {
            finish()
            return
        }
        EmuNative.gameName = intent.getStringExtra(EXTRA_GAME_NAME)
            ?: File(rom).nameWithoutExtension
        EmuNative.crc32 = try {
            CRC32().also { c -> File(rom).inputStream().use { input ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    c.update(buf, 0, n)
                }
            } }.value
        } catch (_: Exception) {
            null
        }
        if (inlinePanel) {
            intent.getStringExtra(EXTRA_CONFIG)?.let { BottomScreenController.lastConfig = it }
            BottomScreenController.showInline(panelBox)
            if (!portrait) CardDeal.show(panelBox, false)
        } else if (intent.getBooleanExtra(EXTRA_SHOW_BOTTOM, false)) {
            intent.getStringExtra(EXTRA_CONFIG)?.let { BottomScreenController.lastConfig = it }
            BottomScreenController.showFor(this)
            BottomScreenController.sendConfig(BottomScreenController.lastConfig)  // it may be there since another language
            BottomScreenController.table?.onSwipe = ::swiped
        }

        stateName = File(rom).nameWithoutExtension
        statesDir = File(filesDir, "emu/states").apply { mkdirs() }
        val saves = File(filesDir, "emu/saves").apply { mkdirs() }
        val system = File(filesDir, "emu/system").apply { mkdirs() }
        val account = RaNative.attach(applicationContext)
        val raUser = account.user
        val raToken = account.token
        if (!raUser.isNullOrEmpty() && !raToken.isNullOrEmpty()) {
            RaNative.nativeLoginWithToken(raUser, raToken)
        }
        applyWideMaps()
        nativeSetMapFile(if (isRudra) mapFile(rom) else "")
        nativeSetAutosavePrefix(File(statesDir, "$stateName.auto").absolutePath)
        val stage = if (isRudra) stageFiles() else ""
        val pictures = if (isRudra) File(cacheDir, "$PICTURES/${File(stage).name}").absolutePath else ""
        nativeHush(isRudra)
        nativeSetStage(stage, pictures, isRudra)
        if (!nativeStart(rom, saves.absolutePath, system.absolutePath)) {
            // A previous session is still shutting down.
            nativeStop()
            nativeSetStage(stage, pictures, isRudra)
            nativeStart(rom, saves.absolutePath, system.absolutePath)
        }
        applyComforts()
        updateFast()
        if (isRudra) applyColors()
        main.post(statsTick)
        main.post(placeTick)
    }

    /** Beside the saves of the same language. */
    private fun mapFile(rom: String): String {
        val dir = File(filesDir, "emu/maps").apply { mkdirs() }
        return File(dir, "${File(rom).nameWithoutExtension}.map").absolutePath
    }

    /**
     * Where the music room of this ROM is kept. It is a state of the core, which another
     * version of the app may not read: old ones are dropped. The pictures are for all of them.
     */
    private fun stageFiles(): String {
        val version = packageManager.getPackageInfo(packageName, 0).longVersionCode
        val dir = File(cacheDir, "rudra-$version")
        val pictures = File(cacheDir, PICTURES).apply { mkdirs() }
        cacheDir.listFiles { f -> f.name.startsWith("rudra-") && f != dir && f != pictures }?.forEach { old ->
            old.deleteRecursively()
        }
        dir.mkdirs()
        return File(dir, "%08x".format(EmuNative.crc32 ?: 0L)).absolutePath
    }

    /** Follows the title's preparation and the soundtrack player of the bottom screen. */
    private val stageTick = object : Runnable {
        override fun run() {
            val (song, progress, _) = EmuNative.nativeStage()
            start?.showWaiting(
                if (progress < 0 && song >= 0) null
                else if (progress < 0) ""
                else "${text("emu_start_waiting", "Making the title screen from your ROM. Only the first time.")}  ${maxOf(progress, 0)} %",
            )
            musicNote.visibility = if (start == null && song >= 0) View.VISIBLE else View.GONE
            nativeHush(start?.covered == true)
            main.postDelayed(this, 80)
        }
    }

    private fun leaveTitle() {
        val view = start ?: return
        start = null
        nativeHush(false)
        root?.removeView(view)
        nativePlayGame()
        updateFast()
        picture.begin()
        main.postDelayed(showTutorial, 700)
    }

    /**
     * Whether the state saved on leaving can be offered: only while the game's own saves are
     * still those it has inside, because loading it would undo a later one.
     */
    private fun canGoOn(rom: File?): Boolean {
        stateName = rom?.nameWithoutExtension ?: return false
        val last = stateFile(EXIT_SLOT)
        val then = File("${last.path}.sram")
        if (!last.exists() || !then.exists()) return false
        val now = saveFile()
        return !now.exists() || now.readBytes().contentEquals(then.readBytes())
    }

    private fun goOnFromLast() = goOnFrom(EXIT_SLOT)

    private fun goOnFrom(slot: Int) {
        leaveTitle()
        saveOrLoad(false, slot)
        recapTries = 20
        main.postDelayed(showRecap, 1000)
    }

    private fun savedSlots() = (0..EXIT_SLOT).filter { stateFile(it).exists() }
    private fun hasOwnSave() = saveFile().let { it.exists() && SaveFile.problem(it.readBytes()) == null }
    private fun canLoad() = hasOwnSave() || savedSlots().isNotEmpty()

    /** From the first page: any state, or the game's own saves, which it offers on its title. */
    private fun openLoad() {
        val slots = savedSlots()
        val rows = listOf(MenuListPage.Item(text("emu_load_cloud", "Look for the most recent game in the cloud"))) + slots.map(::slotRow) + listOfNotNull(MenuListPage.Item(text("emu_load_own", "Those saved inside the game")).takeIf { hasOwnSave() })
        listPage().open(text("emu_start_load", "Load"), text("emu_load_which", "Choose the game to go on with."), { rows }) { i ->
            if (i == 0) lookForNewest() else if (i <= slots.size) goOnFrom(slots[i - 1]) else leaveTitle()
        }
    }

    /** Asked for by the player. Without a cloud yet, it is chosen first. */
    private fun lookForNewest() {
        if (!Cloud.isOn(this)) return openCloud()
        val page = listPage()
        val heading = text("emu_load_cloud", "Look for the most recent game in the cloud")
        var news = text("emu_cloud_looking", "Looking at the cloud…")
        page.open(heading, { news }, { emptyList() }) {}
        Cloud.sync(this) { answer ->
            if (isDestroyed || isFinishing || page.heading != heading) return@sync  // the player has gone on to something else
            when (answer) {
                is Cloud.Answer.Fine -> news = text("emu_cloud_mine", "The most recent game is already on this device")
                is Cloud.Answer.Failed -> news = cloudProblem(answer.why)
                else -> {
                    page.close()
                    return@sync showCloud(answer, asked = true)
                }
            }
            page.update()
        }
    }

    /** Gamepad input on the title screen. */
    private fun startKey(view: StartMenu, event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return true
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_UP -> view.move(-1)
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_DOWN -> view.move(1)
            KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_BUTTON_START -> if (event.repeatCount == 0) view.activate()
            KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BACK ->
                if (event.repeatCount == 0) onBackGesture()
            else -> return super.dispatchKeyEvent(event)
        }
        return true
    }

    /** [code] is one of the translation keys the native module sends in a warning. */
    private fun showRaWarning(code: String) {
        val fallback = when (code) {
            RaEvent.WARN_OFFLINE -> "Achievements will be sent when the connection is back"
            RaEvent.WARN_ROM -> "Could not read the game for achievements"
            else -> "Achievements server error"
        }
        Toast.makeText(this, text(code, fallback), Toast.LENGTH_SHORT).show()
    }

    private fun hideSystemBars() {
        window.insetsController?.let {
            it.hide(WindowInsets.Type.systemBars())
            it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        } ?: run {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
        }
    }

    override fun onResume() {
        super.onResume()
        if (!stopped) nativePause(false)
    }

    override fun onPause() {
        if (!isInPictureInPictureMode) nativePause(true)
        super.onPause()
    }

    // ---- the small window over other apps ----

    private var floating = false

    /** The player goes to another app: the game stays in sight, and goes on. */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        float()
    }

    private fun float() {
        if (isInPictureInPictureMode) return
        if (!PictureMode(this).floats || leaving || isFinishing || start != null || stopped || dealing || raised) return
        if (!packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_PICTURE_IN_PICTURE)) return
        val seen = android.graphics.Rect().also { picture.surface.getGlobalVisibleRect(it) }
        val shape = android.app.PictureInPictureParams.Builder()
            .setAspectRatio(android.util.Rational(4 * frameBaseW, 3 * 256))
            .setSourceRectHint(seen)
            .build()
        try {
            enterPictureInPictureMode(shape)
        } catch (e: IllegalStateException) {
            android.util.Log.w("Rudras", "no small window", e)
        }
    }

    override fun onPictureInPictureModeChanged(isIn: Boolean, newConfig: android.content.res.Configuration) {
        super.onPictureInPictureModeChanged(isIn, newConfig)
        floating = isIn
        picture.floating = isIn
        if (isIn) notice.visibility = View.GONE
        if (portrait && inlinePanel) CardDeal.show(panelBox, !isIn)
        root?.requestLayout()
    }

    /** The screen was off with the game in the small window. */
    override fun onStart() {
        super.onStart()
        if (floating && !stopped) nativePause(false)
        // Meanwhile it may have been played on another device.
        val away = android.os.SystemClock.elapsedRealtime() - awaySince
        if (awaySince > 0 && away > AWAY_MS && start == null && Cloud.isOn(this) && Cloud.auto(this)) {
            Cloud.sync(this) { if (!isDestroyed && !isFinishing && !floating && !menu.isOpen && !quick.isOpen) showCloud(it, asked = false) }
        }
        if (awaySince > 0 && isRudra) lookForUpdates()
        awaySince = 0
    }
    private var awaySince = 0L

    private fun openGuide() {
        goOn()
        float()
        try {
            startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(GUIDE_URL)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: android.content.ActivityNotFoundException) {
            tell(text("emu_guide_failed", "There is no browser to open it"))
        }
    }

    /** The player has said what to do with the game. */
    private var leaving = false

    /** Android may close the app from here on without saying so. */
    override fun onStop() {
        nativePause(true)
        // At once: closing the small window ends the game right after this.
        if (!leaving && start == null && !stateBusy) nativeSaveState(stateFile(EXIT_SLOT).absolutePath)
        if (!isFinishing) {
            awaySince = android.os.SystemClock.elapsedRealtime()
            if (start == null) Cloud.leave(this)
        }
        super.onStop()
    }

    override fun onDestroy() {
        main.removeCallbacks(statsTick)
        main.removeCallbacks(placeTick)
        main.removeCallbacks(stageTick)
        main.removeCallbacks(momentTick)
        main.removeCallbacks(showTutorial)
        main.removeCallbacks(showRecap)
        Updates.onChange = null
        RaNative.eventListener = null
        unlockBanner?.dispose()
        unlockBanner = null
        nativeStop()  // unloads the game, which writes the battery save
        nativeSetSurface(null)
        DsnesBackup.autoBackup(this)
        if (isFinishing && afterClose == null) sendToCloud()
        // Leaving the game closes the panel, also an overlay one (service
        // mode); a recreated activity keeps it.
        if (isFinishing) {
            BottomScreenController.hideAll(this)
            ShaderNative.setPreset(null)  // the shader belongs to the game, not to the app
        } else BottomScreenController.hideIfHostedBy(this)
        super.onDestroy()
        if (running === this) running = null
        afterClose?.also { afterClose = null }?.invoke()
    }

    /** The game has closed: what happens is said over whatever is there. */
    private fun sendToCloud() {
        val app = applicationContext
        val sent = text("emu_cloud_sent", "Game saved in the cloud")
        val other = text("emu_cloud_other", "Not sent: there is another game in the cloud. You can choose when you open this one again.")
        Cloud.leave(app) {
            val message = if (it is Cloud.Answer.Fine && it.sent) sent else if (it is Cloud.Answer.Offer || it is Cloud.Answer.Ask) other else return@leave
            Toast.makeText(app, message, Toast.LENGTH_LONG).show()
        }
    }

    // ---- back gesture ----

    /**
     * From Android 13 the back gesture (a swipe from a side edge) no longer
     * arrives as KEYCODE_BACK, and the system closed the game on it; a thumb could do it by
     * mistake. It goes back from whatever is open, and in the game it asks.
     */
    private fun registerBackGesture() {
        if (Build.VERSION.SDK_INT < 33) return
        onBackInvokedDispatcher.registerOnBackInvokedCallback(
            android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT,
        ) { onBackGesture() }
    }

    private fun onBackGesture() {
        when {
            stateBusy || tutorial.close() || start?.page?.close() == true || quick.close() -> Unit
            menu.isOpen -> closeMenu()
            raised -> changeScreens(false)
            else -> askToLeave(::quitApp)
        }
    }

    /** Nothing closes the game without this question. */
    private fun askToLeave(leave: () -> Unit) {
        if (stateBusy) return
        val title = start != null  // nothing has been played yet
        if (!title && !stopped) stopGame()
        val page = listPage()
        val answers = buildList {
            if (!title) add(text("emu_quit_save", "Save and exit") to {
                keepPlace { ok -> if (ok) leave() else tell(text("emu_state_save_failed", "Could not save the state")) }
            })
            add((if (title) text("emu_quit_confirm", "Exit") else text("emu_quit_lose", "Exit without saving")) to leave)
            add(text("emu_quit_cancel", "Keep playing") to { page.close(); Unit })
        }
        page.open(
            text("emu_quit_title", "Exit the game?"),
            if (title) "" else text("emu_quit_message", "If you save, next time \"Continue\" brings you back to this very moment."),
            { answers.map { MenuListPage.Item(it.first) } },
        ) { answers[it].second() }
        updateFast()
    }

    // ---- buttons inside the game's menus ----

    private fun extraLabel(extra: GamePicture.Extra) = when (extra) {
        GamePicture.Extra.EXIT -> text("emu_quit_confirm", "Exit")
        GamePicture.Extra.CONTROLS -> text("emu_menu_controls", "Controls")
        GamePicture.Extra.MORE -> text("emu_menu_more", "More options")
    }

    private fun onExtra(extra: GamePicture.Extra) {
        when (extra) {
            GamePicture.Extra.EXIT -> askToLeave(::quitApp)
            GamePicture.Extra.CONTROLS -> {
                if (stateBusy || start != null || stopped || dealing) return
                stopGame()
                openControls()
                updateFast()
            }
            GamePicture.Extra.MORE -> openMenu()
        }
    }

    /** How it is played, on the screen or not: from the game's own options, the pause menu and the first page. */
    private fun openControls() {
        val device = DeviceOptions(this)
        fun rows(): List<Pair<MenuListPage.Item, () -> Unit>> = buildList {
            add(MenuListPage.Item(text("emu_pad_off", "Touch screen"), !device.screenPad) to { changePad { screenPad = false } })
            add(MenuListPage.Item(text("emu_pad_on", "On-screen pad"), device.screenPad) to { changePad { screenPad = true } })
            if (device.screenPad) {
                add(MenuListPage.Item(text("emu_pad_size", "Size of the on-screen pad") + ": " + device.padSize.let { text(it.key, it.fallback) }) to {
                    changePad { padSize = PadSize.entries.let { it[(padSize.ordinal + 1) % it.size] } }
                })
                add(MenuListPage.Item(text("emu_pad_opacity", "Opacity of the on-screen pad") + ": ${device.padOpacity} %") to {
                    changePad { padOpacity = PictureMode.OPACITIES.let { it[(it.indexOf(padOpacity) + 1) % it.size] } }
                })
            }
            add(MenuListPage.Item(text("emu_shortcut", "Shortcut on the screen"), device.padShortcut) to { changePad { padShortcut = !padShortcut } })
            if (device.padShortcut) {
                add(MenuListPage.Item(text("emu_shortcut_opacity", "Opacity of the shortcut") + ": ${device.shortcutOpacity} %") to {
                    changePad { shortcutOpacity = PictureMode.OPACITIES.let { it[(it.indexOf(shortcutOpacity) + 1) % it.size] } }
                })
            }
            add(MenuListPage.Item(text("emu_controls_title", "Set up the buttons of a gamepad")) to ::askToSetControls)
        }
        listPage().open(
            text("emu_menu_controls", "Controls"),
            text("emu_controls_hint", "A gamepad works with either of the two."),
            { rows().map { it.first } },
        ) { rows()[it].second() }
    }

    /** They are set in the app's own page: the game, if there is one, is saved, and that page opens. */
    private fun askToSetControls() {
        if (start != null) return leaveGame(MainActivity.TO_CONTROLS)
        val page = listPage()
        val answers = listOf<Pair<String, () -> Unit>>(
            text("emu_quit_save", "Save and exit") to {
                keepPlace { ok -> if (ok) leaveGame(MainActivity.TO_CONTROLS) else tell(text("emu_state_save_failed", "Could not save the state")) }
            },
            text("emu_quit_cancel", "Keep playing") to { page.close(); Unit },
        )
        page.open(
            text("emu_controls_title", "Set up the buttons of a gamepad"),
            text("emu_controls_message", "Set them up in the emulator's menu. \"Continue\" brings you back to this very moment."),
            { answers.map { MenuListPage.Item(it.first) } },
        ) { answers[it].second() }
    }

    // ---- states ----

    /** The disk: two choices, and then the slots. */
    private fun openSaves() {
        if (start != null || stopped || dealing || stateBusy) return
        stopGame()
        quick.open(
            text("emu_saves_title", "Save or load"),
            "",
            { listOf(MenuListPage.Item(text("emu_menu_save", "Save state")), MenuListPage.Item(text("emu_menu_load", "Load state"))) },
        ) { openSlots(save = it == 0) }
        updateFast()
    }

    private fun slotName(slot: Int) = when {
        slot < SLOTS -> "${text("emu_menu_slot", "Slot")} ${slot + 1}"
        slot < EXIT_SLOT -> "${text("emu_menu_auto", "Automatic")} ${slot - SLOTS + 1}"
        else -> text("emu_menu_last", "On leaving")
    }

    private fun slotRow(slot: Int): MenuListPage.Item {
        val file = stateFile(slot)
        return MenuListPage.Item("${slotName(slot)}\n${if (file.exists()) day(file.lastModified()) else text("emu_menu_empty", "Empty")}", picture = StatePicture.of(file))
    }

    private fun openSlots(save: Boolean) {
        val slots = if (save) (0 until SLOTS).toList() else savedSlots()
        val rows = slots.map(::slotRow)
        listPage().open(
            if (save) text("emu_menu_save", "Save state") else text("emu_menu_load", "Load state"),
            when {
                save -> text("emu_save_hint", "Choose where to save this moment.")
                rows.isEmpty() -> text("emu_load_none", "There is nothing saved yet.")
                else -> text("emu_load_hint", "The game goes back to that moment: what you have not saved is lost.")
            },
            { rows },
        ) { i ->
            if (save && stateFile(slots[i]).exists()) askToReplace(slots[i]) else saveOrLoad(save, slots[i])
        }
    }

    private fun askToReplace(slot: Int) {
        val page = listPage()
        page.open(
            "${text("emu_replace_title", "Replace what is there?")} ${slotName(slot)}",
            "",
            { listOf(MenuListPage.Item(text("emu_replace_yes", "Yes, save here")), MenuListPage.Item(text("emu_replace_no", "No, choose another"))) },
        ) { if (it == 0) saveOrLoad(true, slot) else page.close() }
    }

    private fun saveOrLoad(save: Boolean, slot: Int) {
        if (stateBusy) return
        stateBusy = true
        val path = stateFile(slot).absolutePath
        Thread {
            val ok = if (save) nativeSaveState(path) else nativeLoadState(path)
            main.post {
                stateBusy = false
                val message = when {
                    save && ok -> text("emu_state_saved", "State saved")
                    save -> text("emu_state_save_failed", "Could not save the state")
                    ok -> text("emu_state_loaded", "State loaded")
                    else -> text("emu_state_load_failed", "Could not load the state")
                }
                tell(if (ok) "$message · ${slotName(slot)}" else message)
                if (save && ok) DsnesBackup.autoBackup(this)
                if (ok && stopped) goOn()
            }
        }.start()
    }

    /** Saves this moment for "Continue", and then tells [done] how it went. */
    private fun keepPlace(done: (Boolean) -> Unit = {}) {
        if (stateBusy) return
        stateBusy = true
        val path = stateFile(EXIT_SLOT).absolutePath
        Thread {
            val ok = nativeSaveState(path)
            main.post {
                stateBusy = false
                done(ok)
            }
        }.start()
    }

    // ---- pause menu ----

    private fun stateFile(slot: Int) = File(
        statesDir ?: File(filesDir, "emu/states"),
        when {
            slot < SLOTS -> "$stateName.state${slot + 1}"
            slot < EXIT_SLOT -> "$stateName.auto${slot - SLOTS}"
            else -> "$stateName.exit"
        },
    )

    /**
     * L2 on the Thor (and many pads) sends a key event *and* a trigger axis
     * for one press. Both paths call this, so the second one within a short
     * window is ignored instead of closing the menu it just opened.
     */
    private fun toggleMenuFromL2() {
        val now = android.os.SystemClock.uptimeMillis()
        if (now - lastMenuToggle < 400) return
        lastMenuToggle = now
        if (tutorial.isOpen || quick.isOpen) onBackGesture() else if (menu.isOpen) closeMenu() else openMenu()
    }

    private fun openMenu() {
        if (stopped || start != null) return
        stopGame()
        menu.open()
        updateFast()
    }

    private fun closeMenu() {
        if (!menu.isOpen || stateBusy || menu.page.close()) return
        goOn()
    }

    private fun stopGame() {
        nativeTouch(GamePicture.FORGET, 0f, 0f)
        playing.releasePad()
        setRewind(false)
        keyBits = 0
        axisBits = 0
        pushButtons()
        nativePause(true)
    }

    /** Closes whatever is open and goes on playing. */
    private fun goOn() {
        quick.closeAll()
        menu.close()
        updateFast()
        nativePause(false)
    }

    /**
     * Closes the game and shows the first page or the settings. After a change of language the game is in a task
     * of its own: when that ends Android goes to the home screen, as if the app had closed,
     * so the app's own window is brought to the front.
     */
    private fun leaveGame(place: String = MainActivity.TO_LIBRARY) {
        if (isFinishing) return
        leaving = true
        MainActivity.leftGame(place)
        if (isTaskRoot) {
            val library = getSystemService(android.app.ActivityManager::class.java).appTasks
                .firstOrNull { it.taskInfo?.baseIntent?.component?.className == MainActivity::class.java.name }
            if (library != null) {
                library.moveToFront()
            } else {
                startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
        }
        finish()
    }

    /**
     * Closes the game, the bottom screen and the app's first page, which can be in
     * another task than the game (see LibraryBridge.playInternal).
     */
    private fun quitApp() {
        leaving = true
        BottomScreenController.hideAll(this)
        val tasks = getSystemService(android.app.ActivityManager::class.java).appTasks
        finishAndRemoveTask()
        tasks.forEach { it.finishAndRemoveTask() }
    }

    private fun onMenuAction(action: EmulatorMenu.Action) {
        when (action) {
            EmulatorMenu.Action.RESUME -> closeMenu()
            EmulatorMenu.Action.EXIT -> askToLeave { leaveGame() }
            EmulatorMenu.Action.QUIT -> askToLeave(::quitApp)
            EmulatorMenu.Action.SPEED -> {
                comforts.gameSpeed = fixedSpeed % Comforts.MOST_SPEED + 1
                updateFast()
                menu.refresh()
            }
            EmulatorMenu.Action.OPTIONS -> openOptions()
            EmulatorMenu.Action.GUIDE -> openGuide()
            EmulatorMenu.Action.RESET -> {
                if (stateBusy) return
                stateBusy = true
                Thread {
                    val ok = nativeReset()
                    main.post {
                        stateBusy = false
                        if (!ok) {
                            Toast.makeText(this, text("emu_reset_failed", "Could not restart the game"), Toast.LENGTH_SHORT).show()
                        }
                        closeMenu()
                    }
                }.start()
            }
        }
    }

    private fun moveChoice(delta: Int) = if (quick.isOpen) quick.move(delta) else menu.move(delta)

    /** Gamepad input while the menu or a list is open. */
    private fun menuKey(event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return true
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_UP -> moveChoice(-1)
            KeyEvent.KEYCODE_DPAD_DOWN -> moveChoice(1)
            KeyEvent.KEYCODE_DPAD_LEFT -> if (quick.isOpen) quick.move(-1)
            KeyEvent.KEYCODE_DPAD_RIGHT -> if (quick.isOpen) quick.move(1)
            KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER ->
                if (event.repeatCount == 0) (if (quick.isOpen) quick.activate() else menu.activate())
            KeyEvent.KEYCODE_BUTTON_L2 -> if (event.repeatCount == 0) toggleMenuFromL2()
            KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BACK,
            KeyEvent.KEYCODE_BUTTON_START -> if (event.repeatCount == 0) onBackGesture()
        }
        return true
    }

    // ---- input ----

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.isFromSource(InputDevice.SOURCE_GAMEPAD)) playing.padUsed()
        if (event.keyCode == KeyEvent.KEYCODE_BUTTON_R2) {
            r2Key = event.action != KeyEvent.ACTION_UP
            updateFast()
            return true
        }
        if (tutorial.isOpen) return tutorialKey(event)
        start?.let { return startKey(it, event) }
        if (stopped) return menuKey(event)
        // Left stick pressed in: rewind while held.
        if (event.keyCode == KeyEvent.KEYCODE_BUTTON_THUMBL) {
            setRewind(event.action != KeyEvent.ACTION_UP)
            return true
        }
        if (event.keyCode == KeyEvent.KEYCODE_BUTTON_L2) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) toggleMenuFromL2()
            return true
        }
        if (event.keyCode == KeyEvent.KEYCODE_BACK) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) onBackGesture()
            return true
        }
        val bit = keyMap[event.keyCode] ?: return super.dispatchKeyEvent(event)
        playing.padUsed()  // whatever the device says it is
        if (raised && inlinePanel) {  // the game is not in sight: back to it first
            if (event.action == KeyEvent.ACTION_DOWN) changeScreens(false)
            return true
        }
        if ((bit == START || bit == SELECT) && event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 && start == null && !stopped) {
            playing.extraFor(select = bit == SELECT)?.let {
                onExtra(it)
                return true
            }
        }
        when (event.action) {
            KeyEvent.ACTION_DOWN -> keyBits = keyBits or (1 shl bit)
            KeyEvent.ACTION_UP -> keyBits = keyBits and (1 shl bit).inv()
        }
        pushButtons()
        val exit = (1 shl SELECT) or (1 shl START)
        if (keyBits and exit == exit) askToLeave { leaveGame() }
        return true
    }

    /** Hat (D-pad reported as axes) and left stick become D-pad bits. */
    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.source and InputDevice.SOURCE_JOYSTICK != InputDevice.SOURCE_JOYSTICK ||
            event.action != MotionEvent.ACTION_MOVE
        ) return super.onGenericMotionEvent(event)
        // L2 as an analog trigger: open / close the menu on the press.
        val l2 = maxOf(event.getAxisValue(MotionEvent.AXIS_LTRIGGER), event.getAxisValue(MotionEvent.AXIS_BRAKE)) > 0.5f
        if (l2 && !l2Down) toggleMenuFromL2()
        l2Down = l2
        r2Axis = maxOf(event.getAxisValue(MotionEvent.AXIS_RTRIGGER), event.getAxisValue(MotionEvent.AXIS_GAS)) > 0.5f
        updateFast()
        var x = event.getAxisValue(MotionEvent.AXIS_HAT_X)
        var y = event.getAxisValue(MotionEvent.AXIS_HAT_Y)
        if (x == 0f && y == 0f) {
            x = event.getAxisValue(MotionEvent.AXIS_X)
            y = event.getAxisValue(MotionEvent.AXIS_Y)
        }
        var bits = 0
        if (x < -0.5f) bits = bits or (1 shl LEFT)
        if (x > 0.5f) bits = bits or (1 shl RIGHT)
        if (y < -0.5f) bits = bits or (1 shl UP)
        if (y > 0.5f) bits = bits or (1 shl DOWN)
        if (bits != 0 || l2 || r2Axis) playing.padUsed()
        if (tutorial.isOpen) {
            val pressed = bits and menuHat.inv()
            menuHat = bits
            if (pressed and ((1 shl LEFT) or (1 shl UP)) != 0) tutorial.move(-1)
            if (pressed and ((1 shl RIGHT) or (1 shl DOWN)) != 0) tutorial.move(1)
            return true
        }
        start?.let {
            val pressed = bits and menuHat.inv()
            menuHat = bits
            if (pressed and ((1 shl LEFT) or (1 shl UP)) != 0) it.move(-1)
            if (pressed and ((1 shl RIGHT) or (1 shl DOWN)) != 0) it.move(1)
            return true
        }
        if (stopped) {
            // Hat / stick moves the menu once per push.
            val pressed = bits and menuHat.inv()
            menuHat = bits
            if (pressed and (1 shl UP) != 0) moveChoice(-1)
            if (pressed and (1 shl DOWN) != 0) moveChoice(1)
            if (quick.isOpen && pressed and (1 shl LEFT) != 0) quick.move(-1)
            if (quick.isOpen && pressed and (1 shl RIGHT) != 0) quick.move(1)
            return true
        }
        menuHat = bits
        axisBits = bits and DPAD_BITS
        pushButtons()
        return true
    }

    private fun pushButtons() = nativeSetButtons(keyBits or axisBits or padBits)
}
