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

    /** ROM file name without extension. */
    @Volatile var gameName: String? = null
    @Volatile var crc32: Long? = null

    /** 0 idle, 1 playing, 2 paused. */
    @JvmStatic external fun nativeState(): Int
    @JvmStatic external fun nativeReadWram(offset: Int, length: Int): ByteArray?
    /** Plays a song of the running game (Rudra), which waits meanwhile; -1 stops it. */
    @JvmStatic external fun nativePlaySong(song: Int): Boolean

    /** Song playing or -1, preparation 0..100 or -1, 1 at the title. */
    @JvmStatic external fun nativeStage(): IntArray

    /** The world seen so far: see dsnes_emu.cpp. Null when there is none. */
    @JvmStatic external fun nativeMap(version: Int): ByteArray?

    /** Things, mantras and enemies: see rudra_battle.cpp. Empty with no party. */
    @JvmStatic external fun nativeBattle(): String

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
            "playSong" -> result.success(nativePlaySong(call.argument<Int>("song") ?: -1))
            "map" -> result.success(nativeMap(call.argument<Int>("version") ?: 0))
            "battle" -> result.success(nativeBattle())
            "stage" -> result.success(nativeStage().toList())
            else -> result.notImplemented()
        }
    }
}
