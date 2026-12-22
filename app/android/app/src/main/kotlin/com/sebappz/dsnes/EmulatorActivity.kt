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
 * title screen ([StartMenu]) and pause menu ([EmulatorMenu], with L2 or Back).
 *
 * Sound plays through AAudio (see dsnes_emu.cpp). The bottom screen is shown
 * as a Presentation owned by this activity unless the overlay service already
 * shows it; its engine reads work RAM through [EmuNative]. Hold SELECT + START
 * to leave at once.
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
        const val BACK_EXIT_WINDOW_MS = 2000L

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
            KeyEvent.KEYCODE_BUTTON_A to B,
            KeyEvent.KEYCODE_BUTTON_B to A,
            KeyEvent.KEYCODE_BUTTON_X to Y,
            KeyEvent.KEYCODE_BUTTON_Y to X,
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
        @JvmStatic private external fun nativeSetAutosavePrefix(prefix: String)
        @JvmStatic private external fun nativeSetComforts(battle: Boolean, items: Boolean, saves: Boolean)

        /** Width of the picture with the maps in 16:9 (cpp/dsnes_emu.cpp). */
        private const val WIDE_WIDTH = 344
        @JvmStatic private external fun nativeSetStage(prefix: String, pictures: String, title: Boolean)
        @JvmStatic private external fun nativeHush(on: Boolean)
        @JvmStatic private external fun nativePlayGame()
        private const val MAX_SPEED = 3
        private const val REQUEST_EXPORT_SAVE = 4301
        private const val REQUEST_IMPORT_SAVE = 4302
        private const val HINT_PREFS = "hints"
        private const val HINT_TOUCH = "touch"
        private const val HINT_MS = 14000L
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

    private fun newPicture(context: Context) = GamePicture(context, ::nativeTouch) { openMenu() }.also { p ->
        p.baseWidth = frameBaseW
        p.buttonOpacity = PictureMode(this).buttonOpacity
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

    /**
     * The panel comes to the game's screen, dealt like a card, or goes back. With two screens
     * the game goes to the other one, and is still played there.
     */
    private fun changeScreens(up: Boolean): Boolean {
        val table = BottomScreenController.table
        if (dealing || up == raised || start != null || menu.isOpen || (!inlinePanel && table == null)) return false
        dealing = true
        nativeTouch(GamePicture.FORGET, 0f, 0f)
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
        val here = CardDeal(this, if (up) game else panel, if (up) panel else game, up)
        val there = table?.let { CardDeal(it.context, if (up) panel else game, if (up) game else panel, up) }
        deal = here
        val fill = { FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT) }
        root?.addView(here, fill())
        if (there != null) table.addView(there, fill())
        // Under the cards, once they cover it all.
        here.post {
            placeScreens(up)
            val ready = { BottomScreenController.panelReady }
            there?.run { there.leave(ready) {} }
            here.run {
                here.leave(ready) {
                    deal = null
                    dealing = false
                }
            }
        }
    }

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

    /** Time of the first back gesture; a second one within 2 s exits. */
    private var lastBack = 0L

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
    private var fixedSpeed = 1
    private var rewinding = false
    private var pictureId: String? = null
    private var isRudra = false

    /** The title screen's options; null once the game has started. */
    private var start: StartMenu? = null
    private lateinit var musicNote: TextView
    private lateinit var hint: TextView

    private fun note(message: String) = TextView(this).apply {
        text = message
        setTextColor(Color.WHITE)
        background = GameStyle.box(context)
        typeface = GameStyle.font(context)
        textSize = 15f
        setPadding(28, 14, 28, 14)
        visibility = View.GONE
    }

    /** How to play with a finger, the first time only. */
    private fun showHint() {
        val seen = getSharedPreferences(HINT_PREFS, MODE_PRIVATE)
        if (seen.getBoolean(HINT_TOUCH, false)) return
        seen.edit().putBoolean(HINT_TOUCH, true).apply()
        hint.visibility = View.VISIBLE
        main.postDelayed({ hint.visibility = View.GONE }, HINT_MS)
    }
    private var cheats: List<Cheat> = emptyList()
    private val cheatsOn = mutableSetOf<String>()
    private var r2Key = false
    private var r2Axis = false
    private var speed = 1

    private fun updateFast() {
        val held = (r2Key || r2Axis) && !menu.isOpen
        val next = if (held) minOf(fixedSpeed + 1, MAX_SPEED) else fixedSpeed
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
        nativeSetCheats(if (isRudra && comforts[Comforts.Kind.FAST_TEXT]) codes + address + bytes else codes)
    }

    private val comforts by lazy { Comforts(this) }

    fun setComfort(kind: Comforts.Kind, on: Boolean) {
        comforts[kind] = on
        applyComforts()
    }

    private fun applyComforts() {
        nativeSetComforts(
            isRudra && comforts[Comforts.Kind.AUTO_BATTLE],
            isRudra && comforts[Comforts.Kind.MORE_ITEMS],
            isRudra && comforts[Comforts.Kind.AUTOSAVE],
        )
        pushCheats()
    }

    private fun openComforts() = listPage().open(
        text("emu_menu_comforts", "Comforts"),
        text("emu_comforts_hint", "The original has none of these."),
        {
            Comforts.Kind.entries.map { MenuListPage.Item(text(it.key, it.fallback), comforts[it]) } +
                MenuListPage.Item(text("emu_plain_swap", "Turn off the animation when the screens change"), PictureMode(this).plainSwap) +
                MenuListPage.Item("${text("emu_button_opacity", "Opacity of the ≡ button")}: ${PictureMode(this).buttonOpacity} %", null)
        },
    ) { i ->
        when (val kind = Comforts.Kind.entries.getOrNull(i)) {
            null -> if (i == Comforts.Kind.entries.size) PictureMode(this).run { plainSwap = !plainSwap } else nextButtonOpacity()
            else -> setComfort(kind, !comforts[kind])
        }
    }

    private fun listPage() = start?.page ?: menu.page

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

    private fun nextButtonOpacity() {
        val mode = PictureMode(this)
        mode.buttonOpacity = PictureMode.OPACITIES.let { it[(it.indexOf(mode.buttonOpacity) + 1) % it.size] }
        picture.buttonOpacity = mode.buttonOpacity
        below?.buttonOpacity = mode.buttonOpacity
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

    private fun openLanguages() {
        val current = File(intent.getStringExtra(EXTRA_ROM) ?: return)
        val versions = RudraVersions(this).available(current).toList()
        val missing = RudraRom.Language.entries.filter { l -> l.page != null && versions.none { it.first == l } }
        val get = text("emu_get_patch", "Get the patch")
        listPage().open(
            text("emu_menu_language", "Language"),
            text("emu_language_hint", "Changing it restarts the game. Each language keeps its own saves.") +
                if (missing.isEmpty()) "" else "\n" + text("emu_patch_hint", "To add a language, get its patch from its authors' page, put it in the ROM's folder as it is (.zip too), close the app and open it again."),
            {
                versions.map { (language, file) -> MenuListPage.Item(language.label, file == current) } +
                    missing.map { MenuListPage.Item("${it.label}: $get", null) }
            },
        ) { i ->
            missing.getOrNull(i - versions.size)?.let { return@open openPage(it.page!!) }
            versions[i].let { (language, file) -> playIn(language, file) }
        }
    }

    private fun playIn(language: RudraRom.Language, file: File) {
        if (file.path == intent.getStringExtra(EXTRA_ROM) || stateBusy) return
        RudraVersions(this).remember(language)
        startAgain(file)
    }

    /** English, Español and 日本語, always the three: the first screen's own choice. */
    private fun languageChoice(): List<StartMenu.Language> {
        val current = File(intent.getStringExtra(EXTRA_ROM) ?: return emptyList())
        val ready = RudraVersions(this).available(current)
        return listOf(RudraRom.Language.EN, RudraRom.Language.ES, RudraRom.Language.JA).map { language ->
            val file = ready[language]
            StartMenu.Language(language.label, file == current, file != null) {
                if (file != null) playIn(language, file) else openLanguages()
            }
        }
    }

    private fun openPage(url: String) = try {
        startActivity(Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (_: android.content.ActivityNotFoundException) {
        Toast.makeText(this, url, Toast.LENGTH_LONG).show()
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

    private fun openSaveFile() = listPage().open(
        text("emu_menu_savefile", "Save file"),
        text("emu_savefile_hint", "What you save inside the game, as a .srm file that other emulators read. Each language has its own."),
        {
            listOf(
                MenuListPage.Item(text("emu_savefile_export", "Export save file"), null),
                MenuListPage.Item(text("emu_savefile_import", "Import save file"), null),
            )
        },
    ) { i ->
        val request = if (i == 0) {
            val save = saveFile()
            if (!save.exists() || SaveFile.problem(save.readBytes()) != null) {
                say("emu_savefile_none", "There is no save yet: save first inside the game.")
                return@open
            }
            Intent(Intent.ACTION_CREATE_DOCUMENT).putExtra(Intent.EXTRA_TITLE, save.name)
        } else {
            Intent(Intent.ACTION_OPEN_DOCUMENT)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(
                request.addCategory(Intent.CATEGORY_OPENABLE).setType(if (i == 0) "application/octet-stream" else "*/*"),
                if (i == 0) REQUEST_EXPORT_SAVE else REQUEST_IMPORT_SAVE,
            )
        } catch (_: android.content.ActivityNotFoundException) {
            say("emu_savefile_failed", "Could not open or write the file.")
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        val uri = data?.data?.takeIf { resultCode == RESULT_OK } ?: return
        try {
            when (requestCode) {
                REQUEST_EXPORT_SAVE -> {
                    val bytes = saveFile().readBytes()
                    (contentResolver.openOutputStream(uri, "wt") ?: throw java.io.IOException()).use { it.write(bytes) }
                    say("emu_savefile_exported", "Save file exported.")
                }
                REQUEST_IMPORT_SAVE ->
                    askImport((contentResolver.openInputStream(uri) ?: throw java.io.IOException()).use(SaveFile::read))
            }
        } catch (e: Exception) {
            android.util.Log.w("Rudras", "save file: ${e.javaClass.simpleName}")
            say("emu_savefile_failed", "Could not open or write the file.")
        }
    }

    private fun askImport(bytes: ByteArray) {
        when (SaveFile.problem(bytes)) {
            SaveFile.Problem.NOT_A_SAVE -> return say("emu_savefile_wrong", "That is not a save file of this game (.srm, 8 KB).")
            SaveFile.Problem.EMPTY -> return say("emu_savefile_empty", "That file has no saved game in it.")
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
            playing.place = nativePlace()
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
            main.postDelayed(this, 500)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        running = this
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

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
            private val swipe = EdgeSwipe(this, ::changeScreens)

            override fun onInterceptTouchEvent(ev: MotionEvent): Boolean {
                if (hint.visibility == View.VISIBLE && ev.actionMasked == MotionEvent.ACTION_DOWN) hint.visibility = View.GONE
                return swipe.follow(ev)
            }

            @SuppressLint("ClickableViewAccessibility")
            override fun onTouchEvent(event: MotionEvent): Boolean {
                swipe.follow(event)
                return true
            }

            /** Tops and bottoms of the picture and of the panel. */
            private fun areas(w: Int, h: Int): PortraitLayout {
                val l = if (portrait) portraitLayout(w, h, this) else PortraitLayout(0, h, 0, h)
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
                menu.layout(0, 0, w, fullH)
                start?.layout(0, 0, w, fullH)
                musicNote.layout((w - musicNote.measuredWidth) / 2, 0, (w + musicNote.measuredWidth) / 2, musicNote.measuredHeight)
                hint.layout((w - hint.measuredWidth) / 2, areas.gameTop, (w + hint.measuredWidth) / 2, areas.gameTop + hint.measuredHeight)
                deal?.layout(0, 0, w, fullH)
            }
        }
        // Upright, what the picture leaves free is part of the look; on its side it frames the game.
        root.setBackgroundColor(if (portrait && isRudra) GameStyle.NIGHT else Color.BLACK)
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
            stateFile = ::stateFile,
            hidden = buildSet {
                if (!ShaderNative.nativeAvailable() && !isRudra) add(EmulatorMenu.Action.PICTURE)
                if (cheats.isEmpty()) add(EmulatorMenu.Action.CHEATS)
                if (!isRudra) addAll(listOf(EmulatorMenu.Action.COMFORTS, EmulatorMenu.Action.SAVE_FILE))
                if (languages == 0) add(EmulatorMenu.Action.LANGUAGE)
            },
            speedLabel = { "X$fixedSpeed" },
            onAction = ::onMenuAction,
        )
        root.addView(menu, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        musicNote = note(text("emu_music_note", "♪ Playing the soundtrack. The game is waiting."))
        hint = note(text("emu_touch_hint", "Touch where to go, whom to talk to or what to choose. ≡ opens the game's menu; hold it for the pause menu."))
        for (v in listOf(musicNote, hint)) {
            root.addView(v, FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        if (isRudra) {
            start = StartMenu(this, buildList {
                add(text("emu_start_play", "Play") to ::leaveTitle)
                add(text("emu_menu_picture", "Picture") to ::openPictures)
                add(text("emu_menu_comforts", "Comforts") to { openComforts() })
                add(text("emu_menu_cheats", "Cheats") to { openCheats() })
                add(text("emu_menu_savefile", "Save file") to { openSaveFile() })
                add(text("emu_start_settings", "Settings") to { leaveGame(MainActivity.TO_SETTINGS) })
            }, if (languages > 0) languageChoice() else emptyList(), text("emu_start_heading", "El Tesoro de los Rudras"), portrait, CoverArt(this).load()).also {
                root.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            }
            main.post(stageTick)
        } else {
            picture.begin()
        }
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
            BottomScreenController.table?.onSwipe = ::changeScreens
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
        picture.begin()
        showHint()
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
        if (!menu.isOpen) nativePause(false)
    }

    override fun onPause() {
        nativePause(true)
        super.onPause()
    }

    override fun onDestroy() {
        main.removeCallbacks(statsTick)
        main.removeCallbacks(placeTick)
        main.removeCallbacks(stageTick)
        RaNative.eventListener = null
        unlockBanner?.dispose()
        unlockBanner = null
        nativeStop()  // unloads the game, which writes the battery save
        nativeSetSurface(null)
        DsnesBackup.autoBackup(this)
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

    // ---- back gesture ----

    /**
     * From Android 13 the back gesture (a swipe from a side edge) no longer
     * arrives as KEYCODE_BACK, and the system closed the game on it; a thumb
     * on the D-pad could do it by mistake. Now the first gesture only says
     * to do it again, and a second one within 2 seconds exits. With the menu
     * open, the gesture closes the menu.
     */
    private fun registerBackGesture() {
        if (Build.VERSION.SDK_INT < 33) return
        onBackInvokedDispatcher.registerOnBackInvokedCallback(
            android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT,
        ) { onBackGesture() }
    }

    private fun onBackGesture() {
        if (start?.page?.close() == true) return
        if (menu.isOpen) {
            closeMenu()
            return
        }
        if (raised) {
            changeScreens(false)
            return
        }
        val now = android.os.SystemClock.uptimeMillis()
        if (now - lastBack < BACK_EXIT_WINDOW_MS) {
            leaveGame()
            return
        }
        lastBack = now
        Toast.makeText(this, text("emu_back_again", "Do it once more to exit"), Toast.LENGTH_SHORT).show()
    }

    // ---- pause menu ----

    /** The slots after the player's are the ones saved by themselves. */
    private fun stateFile(slot: Int) = File(
        statesDir ?: File(filesDir, "emu/states"),
        if (slot < EmulatorMenu.SLOTS) "$stateName.state${slot + 1}" else "$stateName.auto${slot - EmulatorMenu.SLOTS}",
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
        if (menu.isOpen) closeMenu() else openMenu()
    }

    private fun openMenu() {
        if (menu.isOpen || start != null) return
        nativeTouch(GamePicture.FORGET, 0f, 0f)
        setRewind(false)
        keyBits = 0
        axisBits = 0
        pushButtons()
        nativePause(true)
        menu.open()
        updateFast()
    }

    private fun closeMenu() {
        if (!menu.isOpen || stateBusy) return
        if (menu.cancelConfirm()) return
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
        BottomScreenController.hideAll(this)
        val tasks = getSystemService(android.app.ActivityManager::class.java).appTasks
        finishAndRemoveTask()
        tasks.forEach { it.finishAndRemoveTask() }
    }

    private fun onMenuAction(action: EmulatorMenu.Action, slot: Int) {
        when (action) {
            EmulatorMenu.Action.RESUME -> closeMenu()
            // Not while a state is being saved: closing would cut it short.
            EmulatorMenu.Action.EXIT -> if (!stateBusy) leaveGame()
            EmulatorMenu.Action.QUIT -> if (!stateBusy) quitApp()
            EmulatorMenu.Action.SPEED -> {
                fixedSpeed = fixedSpeed % MAX_SPEED + 1
                updateFast()
                menu.refresh()
            }
            EmulatorMenu.Action.PICTURE -> openPictures()
            EmulatorMenu.Action.CHEATS -> openCheats()
            EmulatorMenu.Action.COMFORTS -> openComforts()
            EmulatorMenu.Action.SAVE_FILE -> openSaveFile()
            EmulatorMenu.Action.LANGUAGE -> openLanguages()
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
            EmulatorMenu.Action.SAVE, EmulatorMenu.Action.LOAD -> {
                if (stateBusy) return
                stateBusy = true
                val save = action == EmulatorMenu.Action.SAVE
                val path = stateFile(slot).absolutePath
                Thread {
                    val ok = if (save) nativeSaveState(path) else nativeLoadState(path)
                    main.post {
                        stateBusy = false
                        val msg = when {
                            save && ok -> text("emu_state_saved", "State saved")
                            save -> text("emu_state_save_failed", "Could not save the state")
                            ok -> text("emu_state_loaded", "State loaded")
                            else -> text("emu_state_load_failed", "Could not load the state")
                        }
                        Toast.makeText(this, msg, Toast.LENGTH_SHORT).show()
                        if (save && ok) DsnesBackup.autoBackup(this)
                        menu.refresh()
                        if (ok) closeMenu()
                    }
                }.start()
            }
        }
    }

    /** Gamepad input while the menu is open. */
    private fun menuKey(event: KeyEvent): Boolean {
        if (event.action != KeyEvent.ACTION_DOWN) return true
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_UP -> menu.move(-1)
            KeyEvent.KEYCODE_DPAD_DOWN -> menu.move(1)
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_BUTTON_L1 -> menu.changeSlot(-1)
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_BUTTON_R1 -> menu.changeSlot(1)
            KeyEvent.KEYCODE_BUTTON_A, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER ->
                if (event.repeatCount == 0) menu.activate()
            KeyEvent.KEYCODE_BUTTON_L2 -> if (event.repeatCount == 0) toggleMenuFromL2()
            KeyEvent.KEYCODE_BUTTON_B, KeyEvent.KEYCODE_BACK,
            KeyEvent.KEYCODE_BUTTON_START -> if (event.repeatCount == 0) closeMenu()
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
        start?.let { return startKey(it, event) }
        if (menu.isOpen) return menuKey(event)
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
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0 && !(raised && changeScreens(false))) openMenu()
            return true
        }
        val bit = keyMap[event.keyCode] ?: return super.dispatchKeyEvent(event)
        if (raised && inlinePanel) {  // the game is not in sight: back to it first
            if (event.action == KeyEvent.ACTION_DOWN) changeScreens(false)
            return true
        }
        when (event.action) {
            KeyEvent.ACTION_DOWN -> keyBits = keyBits or (1 shl bit)
            KeyEvent.ACTION_UP -> keyBits = keyBits and (1 shl bit).inv()
        }
        pushButtons()
        val exit = (1 shl SELECT) or (1 shl START)
        if (keyBits and exit == exit) leaveGame()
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
        start?.let {
            val pressed = bits and menuHat.inv()
            menuHat = bits
            if (pressed and ((1 shl LEFT) or (1 shl UP)) != 0) it.move(-1)
            if (pressed and ((1 shl RIGHT) or (1 shl DOWN)) != 0) it.move(1)
            return true
        }
        if (menu.isOpen) {
            // Hat / stick moves the menu once per push.
            val pressed = bits and menuHat.inv()
            menuHat = bits
            if (pressed and (1 shl UP) != 0) menu.move(-1)
            if (pressed and (1 shl DOWN) != 0) menu.move(1)
            if (pressed and (1 shl LEFT) != 0) menu.changeSlot(-1)
            if (pressed and (1 shl RIGHT) != 0) menu.changeSlot(1)
            return true
        }
        menuHat = bits
        axisBits = bits and DPAD_BITS
        pushButtons()
        return true
    }

    private fun pushButtons() = nativeSetButtons(keyBits or axisBits)
}
