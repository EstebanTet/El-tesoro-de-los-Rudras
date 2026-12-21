package com.sebappz.dsnes

import org.json.JSONObject

/** One cheat: Action Replay codes "AAAAAAVV" joined by "+", written every frame. */
class Cheat(val id: String, val name: String, val codes: List<Pair<Int, Int>>)

object Cheats {
    const val ASSET = "cheats/rudra.json"
    private const val WRAM = 0x7E0000
    private const val WRAM_SIZE = 0x20000

    /** Offsets from $7E0000 with their values; null if any code is not a WRAM one. */
    fun parseCodes(text: String): List<Pair<Int, Int>>? = text.split('+').map { part ->
        val code = part.trim().takeIf { it.length == 8 }?.toLongOrNull(16) ?: return null
        val offset = (code shr 8).toInt() - WRAM
        if (offset !in 0 until WRAM_SIZE) return null
        offset to (code and 0xFF).toInt()
    }

    fun parse(json: String, spanish: Boolean): List<Cheat> {
        val list = JSONObject(json).getJSONArray("cheats")
        return (0 until list.length()).mapNotNull { i ->
            val c = list.getJSONObject(i)
            parseCodes(c.getString("code"))?.let { Cheat(c.getString("id"), c.getString(if (spanish) "es" else "en"), it) }
        }
    }

    /** What nativeSetCheats takes: offset, value, offset, value... */
    fun flatten(cheats: List<Cheat>): IntArray =
        cheats.flatMap { it.codes }.flatMap { listOf(it.first, it.second) }.toIntArray()
}
