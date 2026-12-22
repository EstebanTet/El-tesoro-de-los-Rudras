package com.sebappz.dsnes

import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The in-app emulator as seen by the bottom screen: what is running and its
 * work RAM. Answers `com.sebappz.dsnes/emu` on the bottom engine (see
 * `InAppEmuSource` in Dart). The emulator itself runs in [EmulatorActivity].
 */
object EmuNative {
    init {
        System.loadLibrary("dsnes_emu")
    }

    /** ROM file name without extension, like RetroArch's GET_STATUS name. */
    @Volatile var gameName: String? = null
    @Volatile var crc32: Long? = null

    /** 0 idle, 1 playing, 2 paused. */
    @JvmStatic external fun nativeState(): Int
    @JvmStatic external fun nativeReadWram(offset: Int, length: Int): ByteArray?
    @JvmStatic external fun nativeReadIram(offset: Int, length: Int): ByteArray?
    @JvmStatic external fun nativeWriteWram(offset: Int, data: ByteArray): Boolean
    /** Plays a song of the running game (Rudra), which waits meanwhile; -1 stops it. */
    @JvmStatic external fun nativePlaySong(song: Int): Boolean

    /** Song playing or -1, preparation 0..100 or -1, 1 at the title. */
    @JvmStatic external fun nativeStage(): IntArray

    /** The world seen so far: see dsnes_emu.cpp. Null when there is none. */
    @JvmStatic external fun nativeMap(version: Int): ByteArray?

    /** Things, mantras and enemies: see rudra_battle.cpp. Empty with no party. */
    @JvmStatic external fun nativeBattle(): String

    @JvmStatic external fun nativeSetCrop(
        y: Int, h: Int, clean: Boolean, hideBg: Int, bgModes: Int, cleanLines: Int,
        objPalette: Int, objNameselect: Int, objTiles: IntArray, mathOffModes: Int,
    )

    /** Lines of the 224 shown on the top screen (0 = all), for its layout. */
    @Volatile var cropLines: Int = 0

    /** The cropped strip fills the screen's height (SMK) instead of keeping the picture's scale. */
    @Volatile var cropFill: Boolean = false

    /** Called on the main thread when [cropLines] changes (EmulatorActivity). */
    var onCropChanged: (() -> Unit)? = null
    private val main = android.os.Handler(android.os.Looper.getMainLooper())
    /** RGBA bytes of a rectangle of the last frame, in SNES base pixels. */
    @JvmStatic external fun nativeReadFrame(x: Int, y: Int, w: Int, h: Int): ByteArray?

    /** RGBA bytes of background tiles drawn from VRAM (tilemap words, [cols] wide). */
    @JvmStatic external fun nativeReadTiles(bg: Int, bpp: Int, cols: Int, entries: IntArray): ByteArray?

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> {
                val state = nativeState()
                result.success(
                    mapOf(
                        "state" to state,
                        "gameName" to if (state == 0) null else gameName,
                        "crc32" to if (state == 0) null else crc32,
                    ),
                )
            }
            "readWram" -> {
                val offset = call.argument<Int>("offset") ?: return result.error("bad_args", null, null)
                val length = call.argument<Int>("length") ?: return result.error("bad_args", null, null)
                result.success(nativeReadWram(offset, length))
            }
            "readIram" -> {
                val offset = call.argument<Int>("offset") ?: return result.error("bad_args", null, null)
                val length = call.argument<Int>("length") ?: return result.error("bad_args", null, null)
                result.success(nativeReadIram(offset, length))
            }
            "writeWram" -> {
                // Patches applied together before the next frame (in-app
                // emulator only; RetroArch is never written to).
                val patches = call.argument<List<Map<String, Any>>>("patches")
                    ?: return result.error("bad_args", null, null)
                var ok = true
                for (p in patches) {
                    val offset = (p["offset"] as? Number)?.toInt() ?: return result.error("bad_args", null, null)
                    val bytes = p["bytes"] as? ByteArray ?: return result.error("bad_args", null, null)
                    ok = nativeWriteWram(offset, bytes) && ok
                }
                result.success(ok)
            }
            "playSong" -> result.success(nativePlaySong(call.argument<Int>("song") ?: -1))
            "map" -> result.success(nativeMap(call.argument<Int>("version") ?: 0))
            "battle" -> result.success(nativeBattle())
            "stage" -> result.success(nativeStage().toList())
            "setCrop" -> {
                val y = call.argument<Int>("y") ?: 0
                val h = call.argument<Int>("h") ?: 0
                nativeSetCrop(
                    y, h,
                    call.argument<Boolean>("clean") ?: false,
                    call.argument<Int>("hideBg") ?: 0,
                    call.argument<Int>("bgModes") ?: 1,
                    call.argument<Int>("cleanLines") ?: 0,
                    call.argument<Int>("objPalette") ?: -1,
                    call.argument<Int>("objNameselect") ?: 0,
                    (call.argument<List<Int>>("objTiles") ?: emptyList()).toIntArray(),
                    call.argument<Int>("mathOffModes") ?: 0,
                )
                val fill = call.argument<Boolean>("fill") ?: false
                if (h != cropLines || fill != cropFill) {
                    cropLines = h
                    cropFill = fill
                    main.post { onCropChanged?.invoke() }
                }
                result.success(null)
            }
            "readFrame" -> {
                val x = call.argument<Int>("x") ?: return result.error("bad_args", null, null)
                val y = call.argument<Int>("y") ?: return result.error("bad_args", null, null)
                val w = call.argument<Int>("w") ?: return result.error("bad_args", null, null)
                val h = call.argument<Int>("h") ?: return result.error("bad_args", null, null)
                result.success(nativeReadFrame(x, y, w, h))
            }
            "readTiles" -> {
                val bg = call.argument<Int>("bg") ?: return result.error("bad_args", null, null)
                val bpp = call.argument<Int>("bpp") ?: return result.error("bad_args", null, null)
                val cols = call.argument<Int>("cols") ?: return result.error("bad_args", null, null)
                val entries = call.argument<List<Int>>("entries") ?: return result.error("bad_args", null, null)
                result.success(nativeReadTiles(bg, bpp, cols, entries.toIntArray()))
            }
            else -> result.notImplemented()
        }
    }
}
