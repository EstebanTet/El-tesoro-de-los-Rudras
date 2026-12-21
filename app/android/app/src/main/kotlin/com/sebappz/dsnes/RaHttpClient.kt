package com.sebappz.dsnes

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Worker pool and HTTPS for the achievements module. Requests never run on the emulation or
 * main thread, only go to RetroAchievements' own hosts over TLS, and are never redirected: a
 * login request carries the password. URLs, bodies and tokens are never logged.
 */
object RaHttpClient {
    private const val TIMEOUT_MS = 20_000
    private const val WORKERS = 4

    /** Largest answer read; a bigger one is treated as a failed request. */
    const val MAX_RESPONSE_BYTES = 16 * 1024 * 1024

    /** Largest badge picture read. */
    const val MAX_ICON_BYTES = 1024 * 1024

    private val HOSTS = setOf("retroachievements.org", "media.retroachievements.org")

    private val executor: ExecutorService = Executors.newFixedThreadPool(WORKERS) { task ->
        Thread(task, "ra-http").apply { isDaemon = true }
    }

    fun async(task: () -> Unit) {
        executor.execute(task)
    }

    /** True for an https URL on one of RetroAchievements' hosts. */
    fun isAllowed(url: String): Boolean {
        val parsed = try {
            java.net.URI(url)
        } catch (_: java.net.URISyntaxException) {
            return false
        }
        return parsed.scheme == "https" && parsed.userInfo == null && parsed.host in HOSTS
    }

    fun fetch(url: String, postData: String?, contentType: String?, maxBytes: Int = MAX_RESPONSE_BYTES): RaHttpResponse {
        if (!isAllowed(url)) return FAILED
        var connection: HttpURLConnection? = null
        return try {
            connection = URL(url).openConnection() as HttpURLConnection
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("User-Agent", RaUserAgent.value)
            if (postData != null) {
                connection.requestMethod = "POST"
                connection.doOutput = true
                if (contentType != null) connection.setRequestProperty("Content-Type", contentType)
                connection.outputStream.use { it.write(postData.toByteArray(Charsets.UTF_8)) }
            } else {
                connection.requestMethod = "GET"
            }
            val status = connection.responseCode
            val stream = if (status >= 400) connection.errorStream else connection.inputStream
            val body = stream?.use { readAll(it, maxBytes) } ?: ByteArray(0)
            if (body.size > maxBytes) FAILED else RaHttpResponse(status, body)
        } catch (_: IOException) {
            FAILED
        } catch (_: RuntimeException) {
            FAILED
        } finally {
            connection?.disconnect()
        }
    }

    private val FAILED = RaHttpResponse(0, ByteArray(0))

    /** Reads at most [maxBytes] + 1 bytes, so the caller can tell a too-long answer from a full one. */
    private fun readAll(input: InputStream, maxBytes: Int): ByteArray {
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(8 * 1024)
        while (out.size() <= maxBytes) {
            val n = input.read(buffer, 0, minOf(buffer.size, maxBytes + 1 - out.size()))
            if (n < 0) break
            out.write(buffer, 0, n)
        }
        return out.toByteArray()
    }
}
