package com.sebappz.dsnes

/** "Where was I?", out of the notebook (recap() in dsnes_emu.cpp). The panel shows the same. */
class Recap(
    val story: String,
    val days: Int,
    /** Seconds without playing, or -1. */
    val rest: Long,
    val beasts: Int,
    val inside: Boolean,
    val place: String,
    val before: List<String>,
    /** Who, or nobody, and what. */
    val said: List<Pair<String, String>>,
    val levels: List<Pair<String, Int>>,
) {
    /** Each paragraph: its heading, or none, and its lines. */
    fun paragraphs(text: (String, String) -> String): List<Pair<String, List<String>>> = buildList {
        add("" to listOf(listOfNotNull(
            text("emu_recap_story", "@n's story").replace("@n", story).takeIf { story.isNotEmpty() },
            text("emu_recap_days", "Days passed: @n").replace("@n", "$days"),
        ).joinToString(" · ")))
        val where = if (inside) place else text("emu_recap_world", "World map")
        if (where.isNotEmpty()) add(text("emu_recap_here", "You are in") to listOf(where))
        if (before.isNotEmpty()) add(text("emu_recap_before", "Before, you went through") to listOf(before.joinToString(" → ")))
        if (said.isNotEmpty()) add(text("emu_recap_said", "What was said") to said.map { (who, words) -> if (who.isEmpty()) words else "$who: $words" })
        val done = listOfNotNull(text("emu_recap_beasts", "New enemies: @n").replace("@n", "$beasts").takeIf { beasts > 0 }) +
            levels.map { (who, level) -> text("emu_recap_level", "@who, level @n").replace("@who", who).replace("@n", "$level") }
        if (done.isNotEmpty()) add(text("emu_recap_done", "Last time") to listOf(done.joinToString(" · ")))
    }

    companion object {
        const val LONG_REST = 24 * 3600L

        /** Null while the notebook has nothing yet. */
        fun parse(journal: String): Recap? {
            val lines = journal.split('\n').map { it.split('\t') }
            val about = lines.firstOrNull { it[0] == "a" && it.size == 5 } ?: return null
            val where = lines.firstOrNull { it[0] == "w" && it.size == 4 }
            return Recap(
                about[1], about[2].toIntOrNull() ?: 0, about[3].toLongOrNull() ?: -1, about[4].toIntOrNull() ?: 0,
                where?.get(1) == "1", where?.drop(2)?.filter { it.isNotEmpty() }?.joinToString(" · ").orEmpty(),
                lines.filter { it[0] == "v" && it.size == 2 && it[1].isNotEmpty() }.map { it[1] },
                lines.filter { it[0] == "q" && it.size == 3 }.map { it[1] to it[2] },
                lines.filter { it[0] == "u" && it.size == 3 }.map { it[1] to (it[2].toIntOrNull() ?: 0) },
            )
        }
    }
}
