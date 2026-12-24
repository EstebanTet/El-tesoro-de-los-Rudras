package com.sebappz.dsnes

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * New versions of the port, from its releases on GitHub. It only looks; downloading waits for
 * the player, and Android asks again before installing. Android itself refuses an APK that is
 * not signed as this one, and what is installed over the app keeps its saves.
 *
 * Main thread, except what goes to [worker].
 */
object Updates {
    enum class State { NOTHING, LOOKING, LATEST, FOUND, DOWNLOADING, INSTALLING, FAILED }

    /** [sha256] in lower case, or null when GitHub does not say it. [notes]: the text of its page. */
    class Release(val version: String, val url: String, val size: Long, val sha256: String?, val notes: String = "")

    private const val LATEST = "https://api.github.com/repos/EstebanTet/El-tesoro-de-los-Rudras/releases/latest"
    private const val TAG = "RudrasUpdates"
    private const val PREFS = "updates"
    private const val AUTO = "auto"
    private const val TOLD = "told"
    private const val FOUND = "found"
    private const val AGAIN_MS = 6 * 3600_000L
    private const val RETRY_MS = 30_000L
    private const val TRIES = 4
    private const val TIMEOUT_MS = 20_000
    private const val MAX_ANSWER = 1024 * 1024
    private const val MAX_APK = 200L * 1024 * 1024
    private const val MAX_HOPS = 5
    private const val MAX_BRIEF = 240

    private val main by lazy { Handler(Looper.getMainLooper()) }
    private val worker by lazy { Executors.newSingleThreadExecutor { Thread(it, "updates").apply { isDaemon = true } } }

    var state = State.NOTHING
        private set
    var release: Release? = null
        private set
    /** The last one published, also when it is the one installed. */
    private var newest: Release? = null

    private var busy = false
    private var lookedAt = 0L  // the last time GitHub answered, since the device started

    /** Of the download, from 0 to 100. */
    var percent = 0
        private set
    var onChange: (() -> Unit)? = null

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    fun auto(context: Context) = prefs(context).getBoolean(AUTO, true)
    fun setAuto(context: Context, on: Boolean) = prefs(context).edit().putBoolean(AUTO, on).apply()

    fun installed(context: Context): String = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: ""

    /**
     * Each time the app opens or comes back after a while, if the player wants so. [tell] is only
     * asked about a newer version not told yet, and answers whether it could: each one is told
     * once. What was found is kept: when it came too late to be told, the next time it needs no wait.
     */
    fun lookByItself(context: Context, tell: () -> Boolean) = lookByItself(context.applicationContext, TRIES, tell)

    private fun lookByItself(app: Context, tries: Int, tell: () -> Boolean) {
        if (!auto(app)) return
        if (release == null && !busy) {
            prefs(app).getString(FOUND, null)?.let { runCatching { latest(it) }.getOrNull() }?.takeIf { isNewer(it.version, installed(app)) }?.let {
                newest = it
                release = it
                become(State.FOUND)
            }
        }
        val say = {
            val new = release?.version
            if (state == State.FOUND && isUntold(new, prefs(app).getString(TOLD, null)) && tell()) {
                prefs(app).edit().putString(TOLD, new).apply()
            }
        }
        say()
        if (!isDue(lookedAt, SystemClock.elapsedRealtime())) return
        look(app, quiet = true) {
            say()
            // The network may not be there yet when the device wakes up.
            if (lookedAt == 0L && tries > 1) main.postDelayed({ lookByItself(app, tries - 1, tell) }, RETRY_MS)
        }
    }

    internal fun isDue(looked: Long, now: Long) = looked == 0L || now - looked >= AGAIN_MS
    internal fun isUntold(new: String?, told: String?) = new != null && new != told

    /** [quiet]: without a network nothing is said. */
    fun look(context: Context, quiet: Boolean = false, done: () -> Unit = {}) {
        if (busy || state == State.DOWNLOADING || state == State.INSTALLING) return
        val app = context.applicationContext
        busy = true
        if (release == null) become(State.LOOKING)
        worker.execute {
            val answer = runCatching {
                val text = String(ByteArrayOutputStream().also { get(LATEST, MAX_ANSWER.toLong(), it) }.toByteArray())
                text to latest(text)
            }
            main.post {
                busy = false
                val installing = state == State.DOWNLOADING || state == State.INSTALLING  // what was found before
                answer.onSuccess { (text, it) ->
                    lookedAt = SystemClock.elapsedRealtime()
                    if (installing) return@onSuccess
                    newest = it
                    release = it?.takeIf { new -> isNewer(new.version, installed(app)) }
                    prefs(app).edit().putString(FOUND, text.takeIf { release != null }).apply()
                    become(if (release != null) State.FOUND else State.LATEST)
                }.onFailure {
                    Log.w(TAG, "look: ${it.javaClass.simpleName}")
                    if (!installing && release == null) become(if (quiet) State.NOTHING else State.FAILED)
                }
                done()
            }
        }
    }

    /** The last version, unless it is older than this one, and what it brings in a few words. */
    fun news(context: Context, language: String): Pair<String, String>? {
        val last = newest?.takeUnless { isNewer(installed(context), it.version) } ?: return null
        return brief(last.notes, language)?.let { last.version to it }
    }

    fun install(context: Context) {
        val new = release ?: return
        if (state == State.DOWNLOADING || state == State.INSTALLING) return
        val app = context.applicationContext
        percent = 0
        become(State.DOWNLOADING)
        worker.execute {
            val file = File(app.cacheDir, "update.apk")
            try {
                download(new, file) { now -> main.post { if (now != percent) { percent = now; onChange?.invoke() } } }
                main.post { become(State.INSTALLING) }
                hand(app, file)
            } catch (e: Exception) {
                Log.w(TAG, "install: ${e.javaClass.simpleName}")
                main.post { become(State.FAILED) }
            } finally {
                file.delete()
            }
        }
    }

    private fun become(new: State) {
        state = new
        onChange?.invoke()
    }

    /** Android's answer: it wants to ask the player, or it did not install it. */
    class Answer : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                    @Suppress("DEPRECATION")
                    val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return become(State.FAILED)
                    context.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }
                PackageInstaller.STATUS_SUCCESS -> become(State.NOTHING)
                PackageInstaller.STATUS_FAILURE_ABORTED -> become(if (release != null) State.FOUND else State.NOTHING)
                else -> {
                    Log.w(TAG, "refused: ${intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)}")
                    become(State.FAILED)
                }
            }
        }
    }

    private fun hand(context: Context, apk: File) {
        val installer = context.packageManager.packageInstaller
        installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }  // those left halfway
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)  // nothing else can come in
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("app", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            val mutable = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            session.commit(
                PendingIntent.getBroadcast(context, id, Intent(context, Answer::class.java), PendingIntent.FLAG_UPDATE_CURRENT or mutable).intentSender,
            )
        }
    }

    // ---- no Android from here on, see UpdatesTest ----

    /** The release in GitHub's answer, or null when it has no version or no APK to share. */
    fun latest(json: String): Release? {
        val all = JSONObject(json)
        val version = numbers(all.optString("tag_name")) ?: numbers(all.optString("name")) ?: return null
        val assets = all.optJSONArray("assets") ?: return null
        val apk = (0 until assets.length()).map(assets::getJSONObject).firstOrNull {
            val name = it.optString("name").lowercase()
            name.endsWith(".apk") && "compartir" !in name
        } ?: return null
        val url = apk.optString("browser_download_url").takeIf(::isAllowed) ?: return null
        return Release(
            version.joinToString("."), url, apk.optLong("size"),
            apk.optString("digest").takeIf { it.startsWith("sha256:") }?.substringAfter(':')?.lowercase(),
            all.optString("body"),
        )
    }

    /** The line of the release's text that sums it up: "**En breve:** ...", "**In short:** ..." for the other languages. */
    fun brief(notes: String, language: String): String? {
        val lead = if (language == "es") "En breve:" else "In short:"
        val plain = notes.lineSequence().map { it.filterNot { c -> c in "*_`" }.trim() }
        return plain.firstOrNull { it.startsWith(lead, ignoreCase = true) }
            ?.drop(lead.length)?.trim()?.take(MAX_BRIEF)?.ifEmpty { null }
    }

    /** The tags are written by hand: "1.5.4", "v.1.5.3". */
    private fun numbers(text: String): List<Int>? =
        Regex("""(\d{1,6})\.(\d{1,6})(?:\.(\d{1,6}))?""").find(text)?.groupValues?.drop(1)?.map { it.toIntOrNull() ?: 0 }

    fun isNewer(version: String, than: String): Boolean {
        val a = numbers(version) ?: return false
        val b = numbers(than) ?: return false
        for (i in a.indices) if (a[i] != b[i]) return a[i] > b[i]
        return false
    }

    fun isAllowed(url: String): Boolean {
        val at = runCatching { java.net.URI(url) }.getOrNull() ?: return false
        val host = at.host ?: return false
        return at.scheme == "https" && at.userInfo == null &&
            (host == "github.com" || host == "api.github.com" || host.endsWith(".githubusercontent.com"))
    }

    fun download(release: Release, to: File, progress: (Int) -> Unit) {
        val sum = MessageDigest.getInstance("SHA-256")
        to.outputStream().use { file ->
            var done = 0L
            get(release.url, MAX_APK, object : OutputStream() {
                override fun write(b: Int) = write(byteArrayOf(b.toByte()), 0, 1)
                override fun write(b: ByteArray, off: Int, len: Int) {
                    file.write(b, off, len)
                    sum.update(b, off, len)
                    done += len
                    if (release.size > 0) progress((done * 100 / release.size).toInt().coerceAtMost(100))
                }
            })
        }
        if (release.size > 0 && to.length() != release.size) throw IOException("size")
        val got = sum.digest().joinToString("") { "%02x".format(it) }
        if (release.sha256 != null && got != release.sha256) throw IOException("sum")
    }

    /** GitHub sends the files from another of its hosts: each step is checked. */
    private fun get(from: String, most: Long, to: OutputStream) {
        var url = from
        repeat(MAX_HOPS) {
            if (!isAllowed(url)) throw IOException("host")
            val connection = URL(url).openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = TIMEOUT_MS
                connection.readTimeout = TIMEOUT_MS
                connection.instanceFollowRedirects = false
                connection.setRequestProperty("User-Agent", "Rudras-port")
                when (val status = connection.responseCode) {
                    200 -> return connection.inputStream.use { copy(it, to, most) }
                    301, 302, 303, 307, 308 ->
                        url = URL(URL(url), connection.getHeaderField("Location") ?: throw IOException("location")).toString()
                    else -> throw IOException("status $status")
                }
            } finally {
                connection.disconnect()
            }
        }
        throw IOException("hops")
    }

    private fun copy(from: InputStream, to: OutputStream, most: Long) {
        val part = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val n = from.read(part)
            if (n < 0) return
            total += n
            if (total > most) throw IOException("too big")
            to.write(part, 0, n)
        }
    }
}
