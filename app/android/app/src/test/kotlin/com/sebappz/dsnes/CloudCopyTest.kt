package com.sebappz.dsnes

import com.sebappz.dsnes.CloudCopy.Next
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CloudCopyTest {
    private fun next(mine: String, changed: Boolean, there: String?, hasGame: Boolean = true) =
        CloudCopy.next(mine.split(' ').filter { it.isNotEmpty() }, changed, hasGame, there?.split(' '))

    @Test
    fun oneDeviceAtATime() {
        assertEquals(Next.SEND, next("", true, null))
        assertEquals(Next.SAME, next("", false, null, hasGame = false))
        assertEquals(Next.SAME, next("b a", false, "b a"))
        assertEquals(Next.SEND, next("b a", true, "b a"))
        assertEquals(Next.OFFER, next("a", false, "c b a"))
    }

    @Test
    fun aNewDevice() {
        assertEquals(Next.OFFER, next("", true, "b a", hasGame = false))
        assertEquals("what it had is not lost", Next.ASK, next("", true, "b a"))
    }

    @Test
    fun bothHavePlayed() {
        assertEquals(Next.ASK, next("a", true, "b a"))
        assertEquals("from the same one, each on its own", Next.ASK, next("c a", false, "b a"))
        assertEquals(Next.ASK, next("a", false, "z"))
    }

    /** The cloud still shows what it had before the last time. */
    @Test
    fun aCloudBehind() {
        assertEquals(Next.SEND, next("c b a", false, "b a"))
        assertEquals(Next.SEND, next("c b a", true, "b a"))
    }

    /** Two devices and a cloud that may answer late: nothing that was played can go unnoticed. */
    @Test
    fun nothingIsLostWhateverTheOrder() {
        class Device(var marks: List<String> = emptyList(), var played: Set<Int> = emptySet(), var changed: Boolean = false)
        repeat(3000) { seed ->
            val r = kotlin.random.Random(seed)
            val devices = List(2) { Device() }
            val cloud = mutableListOf<Pair<List<String>, Set<Int>>>()  // all it has ever had
            val kept = mutableSetOf<Int>()  // put aside when the player chose the other
            var n = 0
            repeat(30) {
                val d = devices[r.nextInt(2)]
                if (r.nextInt(3) > 0) {
                    d.played += n++
                    d.changed = true
                }
                val seen = cloud.getOrNull(cloud.size - 1 - if (r.nextInt(4) == 0) 1 else 0) ?: cloud.lastOrNull()
                fun send(there: List<String> = emptyList()) {
                    d.marks = if (d.changed || d.marks.isEmpty() || there.isNotEmpty()) CloudCopy.after("m${n++}", d.marks, there) else d.marks
                    d.changed = false
                    cloud += d.marks to d.played
                }
                fun take(copy: Pair<List<String>, Set<Int>>) {
                    kept += d.played - copy.second
                    d.marks = copy.first
                    d.played = copy.second
                    d.changed = false
                }
                when (CloudCopy.next(d.marks, d.changed, d.played.isNotEmpty(), seen?.first)) {
                    Next.SAME -> Unit
                    Next.SEND -> send()
                    Next.OFFER -> {
                        assertTrue("an offer never leaves anything behind", seen!!.second.containsAll(d.played - kept))
                        take(seen)
                    }
                    Next.ASK -> if (r.nextBoolean()) take(seen!!) else {
                        kept += seen!!.second - d.played
                        send(seen.first)
                    }
                }
                // Whatever was played is on a device or was put aside by the player's choice.
                val somewhere = devices.flatMap { it.played } + kept
                assertTrue("seed $seed", cloud.all { (_, all) -> somewhere.containsAll(all) })
            }
        }
    }

    private fun save(n: Int) = ByteArray(SaveFile.SIZE) { (it * n).toByte() }

    @Test
    fun theDigestIsOfWhatIsPlayed() {
        val a = mapOf("saves/G.srm" to save(3), "states/G.exit" to byteArrayOf(1))
        assertEquals(CloudCopy.digest(a), CloudCopy.digest(mapOf("states/G.exit" to byteArrayOf(1), "saves/G.srm" to save(3), "states/G.exit.pic" to byteArrayOf(9), "maps/G.map" to byteArrayOf(2))))
        assertNotEquals(CloudCopy.digest(a), CloudCopy.digest(a + ("states/G.exit" to byteArrayOf(2))))
        assertTrue(CloudCopy.hasGame(a))
        assertFalse("a cartridge nobody has saved on", CloudCopy.hasGame(mapOf("saves/G.srm" to ByteArray(SaveFile.SIZE) { -1 }, "maps/G.map" to byteArrayOf(1))))
    }

    @Test
    fun whatTheCardSays() {
        val moment = Moment(listOf(Fellow("Sion", 0, 14), Fellow("Foxy", 1, 13)), "Castillo de Kryuun")
        assertEquals(moment, Moment.of(JSONObject(moment.toJson().toString())))
        assertEquals(Moment(), Moment.of(null))
        val copy = CloudCopy(byteArrayOf(), mapOf("saves/G.srm" to save(3)), JSONObject().put("lineage", JSONArray(listOf("b", "a"))).put("device", "Thor"))
        assertEquals(listOf("b", "a"), copy.lineage)
        assertEquals("one exported by hand has marks too", 1, CloudCopy(byteArrayOf(), emptyMap(), JSONObject()).lineage.size)
    }
}
