package com.sebappz.dsnes

import android.os.Handler
import android.os.Looper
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

    /** The world, or with [area] the place the player is in, seen so far: see dsnes_emu.cpp. Null when there is none. */
    @JvmStatic external fun nativeMap(version: Int, area: Boolean): ByteArray?

    /** Things, mantras and enemies: see rudra_battle.cpp. Empty with no party. */
    @JvmStatic external fun nativeBattle(): String

    /** Places and what has been said: see dsnes_emu.cpp. */
    @JvmStatic external fun nativeJournal(version: Int): String

    /** Chooses in the battle for the player; phase 0 goes back. */
    @JvmStatic external fun nativeHand(phase: Int, row: Int, page: Int)

    /** Walks to a block of the world, or with [area] of the place the player is in. */
    @JvmStatic external fun nativeTravel(area: Boolean, x: Int, y: Int)

    /** Wears ([wear]: character, place and thing, 0 to take off) or casts (mantra, who and on whom). Takes about a second. */
    @JvmStatic external fun nativeMenu(wear: Boolean, a: Int, b: Int, c: Int): Boolean

    /** Takes about a second. */
    @JvmStatic external fun nativeUseItem(id: Int, slot: Int): Boolean

    /** Takes about a second. What the answer means: Written, in cpp/write_mantra.h. */
    @JvmStatic external fun nativeWriteMantra(word: String): Int

    /** Whether the panel has something to ask (RudraKeepDialog): with one screen, it has to be brought. */
    @JvmStatic external fun nativeAsks(): Boolean
    /** Out of the list (0), from it to the reserve (1), back (2) or out of the reserve (3); those of the other stories (4), or not (5): moveWord, in dsnes_emu.cpp. */
    @JvmStatic external fun nativeMoveMantra(n: Int, how: Int): Boolean

    /** Width and height, 2 bytes each, and RGBA: see cpp/fighter_art.h. */
    @JvmStatic external fun nativeFighterArt(number: Int): ByteArray?

    private val main = Handler(Looper.getMainLooper())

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
            "map" -> result.success(nativeMap(call.argument<Int>("version") ?: 0, call.argument<Boolean>("area") ?: false))
            "battle" -> {
                val text = nativeBattle()
                val on = { kind: Comforts.Kind -> EmulatorActivity.running?.hasComfort(kind) ?: true }
                // "n", without numbers in the enemies' life; "v", without their life at all; "w", without what they are weak to.
                val hidden = (if (on(Comforts.Kind.ENEMY_NUMBERS)) "" else "n\n") + (if (on(Comforts.Kind.ENEMY_LIFE)) "" else "v\n") +
                    if (on(Comforts.Kind.ENEMY_WEAKNESS)) "" else "w\n"
                result.success(if (text.isEmpty()) text else text + hidden)
            }
            "journal" -> result.success(nativeJournal(call.argument<Int>("version") ?: 0))
            "travel" -> {
                EmulatorActivity.running?.showGame()  // first: changing screens drops what the finger was doing
                nativeTravel(call.argument<Boolean>("area") ?: false, call.argument<Int>("x") ?: 0, call.argument<Int>("y") ?: 0)
                result.success(null)
            }
            "wear", "cast" -> {
                val (a, b, c) = listOf("a", "b", "c").map { call.argument<Int>(it) ?: 0 }
                Thread {
                    val ok = nativeMenu(call.method == "wear", a, b, c)
                    main.post { result.success(ok) }
                }.start()
            }
            "hand" -> {
                nativeHand(call.argument<Int>("phase") ?: 0, call.argument<Int>("row") ?: 0, call.argument<Int>("page") ?: 0)
                result.success(null)
            }
            "autoBattle" -> {
                EmulatorActivity.running?.setComfort(Comforts.Kind.AUTO_BATTLE, call.argument<Boolean>("on") ?: false)
                result.success(null)
            }
            "enemyNumbers" -> {
                EmulatorActivity.running?.setComfort(Comforts.Kind.ENEMY_NUMBERS, call.argument<Boolean>("on") ?: true)
                result.success(null)
            }
            "enemyLife" -> {
                EmulatorActivity.running?.setComfort(Comforts.Kind.ENEMY_LIFE, call.argument<Boolean>("on") ?: true)
                result.success(null)
            }
            "enemyWeakness" -> {
                EmulatorActivity.running?.setComfort(Comforts.Kind.ENEMY_WEAKNESS, call.argument<Boolean>("on") ?: true)
                result.success(null)
            }
            "useItem" -> {
                val id = call.argument<Int>("id") ?: 0
                val slot = call.argument<Int>("slot") ?: 0
                Thread {
                    val ok = nativeUseItem(id, slot)
                    main.post { result.success(ok) }
                }.start()
            }
            "writeMantra" -> {
                val word = call.argument<String>("word") ?: ""
                Thread {
                    val answer = nativeWriteMantra(word)
                    main.post { result.success(answer) }
                }.start()
            }
            "moveMantra" -> {
                val n = call.argument<Int>("n") ?: -1
                val how = call.argument<Int>("how") ?: 0
                Thread {
                    val ok = nativeMoveMantra(n, how)
                    main.post { result.success(ok) }
                }.start()
            }
            "fighterArt" -> result.success(nativeFighterArt(call.argument<Int>("number") ?: 0))
            "stage" -> result.success(nativeStage().toList())
            else -> result.notImplemented()
        }
    }
}
