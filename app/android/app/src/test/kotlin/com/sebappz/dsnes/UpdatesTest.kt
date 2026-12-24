package com.sebappz.dsnes

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdatesTest {
    private fun answer(tag: String, vararg files: String) =
        """{"tag_name":"$tag","name":"El tesoro de los Rudras","assets":[${files.joinToString(",") {
            """{"name":"$it","size":7,"digest":"sha256:AB12","browser_download_url":"https://github.com/EstebanTet/El-tesoro-de-los-Rudras/releases/download/x/$it"}"""
        }}]}"""

    @Test
    fun readsTheRelease() {
        val r = Updates.latest(answer("v.1.5.6", "notas.txt", "El-Tesoro-1.5.6.apk"))!!
        assertEquals("1.5.6", r.version)
        assertTrue(r.url.endsWith("/El-Tesoro-1.5.6.apk"))
        assertEquals("ab12", r.sha256)
        assertEquals(7L, r.size)
    }

    @Test
    fun withoutVersionOrFileThereIsNothing() {
        assertNull(Updates.latest(answer("port", "a.apk")))
        assertNull(Updates.latest(answer("1.5.6")))
        assertNull(Updates.latest(answer("1.5.6", "notas.txt")))
        // The build with the game inside is never offered.
        assertNull(Updates.latest(answer("1.5.6", "Personal-con-juego-1.5.6-NO-COMPARTIR.apk")))
    }

    @Test
    fun theReleaseSumsItselfUp() {
        val text = "# 1.5.8\r\n\r\n**En breve:** más fácil.\r\n**In short:** easier, `2` ways.\r\n\r\n- otra cosa"
        assertEquals("más fácil.", Updates.brief(text, "es"))
        assertEquals("easier, 2 ways.", Updates.brief(text, "en"))
        assertEquals("easier, 2 ways.", Updates.brief(text, "ja"))
        assertNull(Updates.brief("- una cosa", "es"))
        assertNull(Updates.brief("En breve:", "es"))
        assertEquals("", Updates.latest(answer("1.5.8", "a.apk"))!!.notes)
    }

    @Test
    fun comparesVersionsAsNumbers() {
        assertTrue(Updates.isNewer("1.5.10", "1.5.9"))
        assertTrue(Updates.isNewer("2.0", "1.9.9"))
        assertFalse(Updates.isNewer("1.5.5", "1.5.5"))
        assertFalse(Updates.isNewer("1.5.4", "1.5.5"))
        assertFalse(Updates.isNewer("1.5.4", ""))
    }

    @Test
    fun looksAgainAfterAWhile() {
        val hour = 3600_000L
        assertTrue(Updates.isDue(0, 5))
        assertFalse(Updates.isDue(hour, 2 * hour))
        assertTrue(Updates.isDue(hour, 7 * hour))
    }

    @Test
    fun eachVersionIsToldOnce() {
        assertTrue(Updates.isUntold("1.5.8", null))
        assertTrue(Updates.isUntold("1.5.8", "1.5.7"))
        assertFalse(Updates.isUntold("1.5.8", "1.5.8"))
        assertFalse(Updates.isUntold(null, null))
    }

    @Test
    fun onlyFromGitHub() {
        assertTrue(Updates.isAllowed("https://release-assets.githubusercontent.com/a?b=c"))
        assertFalse(Updates.isAllowed("http://github.com/a.apk"))
        assertFalse(Updates.isAllowed("https://github.com.example.org/a.apk"))
        assertFalse(Updates.isAllowed("https://notgithubusercontent.com/a.apk"))
        assertFalse(Updates.isAllowed("https://github.com@example.org/a.apk"))
    }
}
