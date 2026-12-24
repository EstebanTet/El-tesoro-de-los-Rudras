package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RecapTest {
    private val plain = { _: String, fallback: String -> fallback }

    @Test fun tellsWhatTheNotebookKnows() {
        val r = Recap.parse("7\nw\t1\tVad\tInn\nt\tVad\t\tHi\na\tSion\t3\t90000\t2\nv\tTower\nv\tRuins\nq\tFoxy\tLet's go!\nq\t\tClosed.\nu\tFoxy\t6\n")!!
        assertEquals(90000L, r.rest)
        assertEquals(
            listOf(
                "" to listOf("Sion's story · Days passed: 3"),
                "You are in" to listOf("Vad · Inn"),
                "Before, you went through" to listOf("Tower → Ruins"),
                "What was said" to listOf("Foxy: Let's go!", "Closed."),
                "Last time" to listOf("New enemies: 2 · Foxy, level 6"),
            ),
            r.paragraphs(plain),
        )
    }

    @Test fun littleOrNothingKnown() {
        assertNull(Recap.parse(""))
        assertNull(Recap.parse("3\nw\t0\t\t\n"))
        val r = Recap.parse("3\nw\t0\t\t\na\t\t0\t-1\t0\n")!!
        assertEquals(listOf("" to listOf("Days passed: 0"), "You are in" to listOf("World map")), r.paragraphs(plain))
    }
}
