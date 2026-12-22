package com.sebappz.dsnes

import org.json.JSONObject

/**
 * One cheat: codes joined by "+". An Action Replay code "AAAAAAVV" is written to RAM every frame;
 * "AAAAAA:OLD>NEW" changes the bytes OLD of the game's own code while the cheat is on.
 */
class Cheat(val id: String, val name: String, val codes: List<Pair<Int, Int>>)

object Cheats {
    const val ASSET = "cheats/rudra.json"
    private const val WRAM = 0x7E0000
    private const val WRAM_SIZE = 0x20000

    private val ROM_CODE = Regex("([C-F][0-9A-F]{5}):((?:[0-9A-F]{2})+)>((?:[0-9A-F]{2})+)")

    /**
     * RAM codes as offset from $7E0000 and value; ROM ones, byte by byte, as address and
     * old * 256 + new. Null if any code is wrong.
     */
    fun parseCodes(text: String): List<Pair<Int, Int>>? = text.split('+').flatMap { part ->
        ROM_CODE.matchEntire(part.trim())?.let { match ->
            val (address, old, new) = match.destructured
            if (old.length != new.length) return null
            return@flatMap old.chunked(2).zip(new.chunked(2)).mapIndexed { i, (a, b) ->
                address.toInt(16) + i to (a.toInt(16) shl 8 or b.toInt(16))
            }
        }
        val code = part.trim().takeIf { it.length == 8 }?.toLongOrNull(16) ?: return null
        val offset = (code shr 8).toInt() - WRAM
        if (offset !in 0 until WRAM_SIZE) return null
        listOf(offset to (code and 0xFF).toInt())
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
