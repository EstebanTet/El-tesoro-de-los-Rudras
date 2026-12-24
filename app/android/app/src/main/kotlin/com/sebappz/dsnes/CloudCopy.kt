package com.sebappz.dsnes

import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

/** Someone of the party, for the card of a copy. [look]: whose face it is (faces.h). */
data class Fellow(val name: String, val look: Int, val level: Int)

/** What the player recognises a game by. */
data class Moment(val party: List<Fellow> = emptyList(), val place: String = "") {
    fun toJson(): JSONObject = JSONObject().put("place", place).put("party", JSONArray().also { all ->
        party.forEach { all.put(JSONObject().put("name", it.name).put("look", it.look).put("level", it.level)) }
    })

    companion object {
        fun of(json: JSONObject?): Moment {
            val all = json?.optJSONArray("party") ?: return Moment(place = json?.optString("place").orEmpty())
            return Moment(
                (0 until minOf(all.length(), 4)).mapNotNull(all::optJSONObject).map { Fellow(it.optString("name"), it.optInt("look", -1), it.optInt("level")) },
                json.optString("place"),
            )
        }
    }
}

/**
 * A `.rudras` file with only what is played (no settings: two devices are not set up alike), and
 * where it comes from: [lineage] has a mark for each time it was sent, the last one first.
 */
class CloudCopy(val file: ByteArray, val entries: Map<String, ByteArray>, manifest: JSONObject) {
    val digest = digest(entries)
    val lineage: List<String> = manifest.optJSONArray("lineage")?.let { a -> List(a.length()) { a.optString(it) } }
        ?.ifEmpty { null } ?: listOf("copy:$digest")  // one exported by hand
    val device: String = manifest.optString("device")
    val time = manifest.optLong("created")
    val moment = Moment.of(manifest.optJSONObject("moment"))
    val language: String? = manifest.optString("language").ifEmpty { null } ?: DsnesBackup.language(entries)
    val hasGame get() = hasGame(entries)

    enum class Next {
        /** Both are the same. */
        SAME,

        /** This device has gone on from what is there. */
        SEND,

        /** The other device has gone on from what is here. */
        OFFER,

        /** Both have gone on, or they have nothing to do with each other: only the player knows. */
        ASK,
    }

    companion object {
        const val MOST_MARKS = 200

        fun of(file: ByteArray): CloudCopy {
            val entries = DsnesBackup.entries(DsnesBackup.open(file, null))
            return CloudCopy(file, entries, DsnesBackup.manifest(entries))
        }

        /**
         * What there is to do. Clocks have no say: one may be wrong. [mine]: the marks of what was
         * last sent or taken here; [changed]: it has been played since; [there]: the marks of the
         * cloud, null when there is nothing yet.
         *
         * A cloud can show for a while what it had before. Then the other device sends over
         * something it has not seen, and its marks lack ours: that is ASK, on this one.
         */
        fun next(mine: List<String>, changed: Boolean, hasGame: Boolean, there: List<String>?): Next = when {
            there.isNullOrEmpty() -> if (hasGame) Next.SEND else Next.SAME
            !hasGame -> Next.OFFER
            mine.isEmpty() -> Next.ASK
            there[0] == mine[0] -> if (changed) Next.SEND else Next.SAME
            mine[0] in there -> if (changed) Next.ASK else Next.OFFER
            there[0] in mine -> Next.SEND
            else -> Next.ASK
        }

        /** Marks for what goes on from both. */
        fun after(mark: String, mine: List<String>, there: List<String> = emptyList()) =
            (listOf(mark) + mine + there).distinct().take(MOST_MARKS)

        private fun isPlayed(path: String, bytes: ByteArray) =
            (path.startsWith("saves/") && path.endsWith(".srm") && SaveFile.problem(bytes) == null) ||
                (path.startsWith("states/") && DsnesBackup.isState(path))

        fun hasGame(entries: Map<String, ByteArray>) = entries.any { (path, bytes) -> isPlayed(path, bytes) }

        /** The same for the same saves and states, whatever goes with them. */
        fun digest(entries: Map<String, ByteArray>): String {
            val sum = MessageDigest.getInstance("SHA-256")
            entries.filter { (path, bytes) -> isPlayed(path, bytes) }.toSortedMap().forEach { (path, bytes) ->
                sum.update("$path\u0000${bytes.size}\u0000".toByteArray())
                sum.update(bytes)
            }
            return sum.digest().joinToString("") { "%02x".format(it) }
        }
    }
}
