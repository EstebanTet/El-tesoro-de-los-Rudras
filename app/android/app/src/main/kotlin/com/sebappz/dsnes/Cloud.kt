package com.sebappz.dsnes

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.Settings
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * The same game on several devices, through one file that the player keeps in their own cloud
 * (Google Drive, OneDrive…). The file is chosen in Android's own picker, so there is no account
 * here, and only that file can be seen. Which copy goes on from which is in [CloudCopy].
 *
 * Nothing is written over what has not been seen here, and what is replaced on this device is kept
 * first among the [previous] ones.
 */
object Cloud {
    private const val TAG = "RudrasCloud"
    private const val PREFS = "dsnes_backup"  // out of Android's own backup: the permission is of this install
    private const val FILE = "cloudFile"
    private const val AUTO = "cloudAuto"
    private const val MARKS = "cloudMarks"
    private const val DIGEST = "cloudDigest"
    private const val SENDING = "cloudSending"
    private const val DEVICE = "cloudDevice"
    private const val TIME = "cloudTime"
    private const val GRANT = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private const val KEPT = 10
    private const val OPEN_MS = 45_000L
    const val JOB = 7301

    sealed interface Answer {
        /** Nothing to ask. [sent]: it was sent now. */
        class Fine(val sent: Boolean) : Answer
        class Offer(val there: CloudCopy) : Answer
        class Ask(val here: CloudCopy, val there: CloudCopy) : Answer
        class Failed(val why: Why) : Answer
    }

    enum class Why { NO_ANSWER, NO_PERMISSION, NOT_OURS, NEWER }

    private val main by lazy { Handler(Looper.getMainLooper()) }

    /** The network can take long: apart from the copies on this device, and one at a time. */
    private val worker = Executors.newSingleThreadExecutor()

    /** Marks and files change together; each time the player's choice changes them, [turn] does. */
    private val lock = Any()
    private var turn = 0

    @Volatile var busy = false
        private set
    @Volatile var failed: Why? = null
        private set

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun file(context: Context): Uri? = prefs(context).getString(FILE, null)?.let(Uri::parse)
    private fun marks(context: Context) = prefs(context).getString(MARKS, null).orEmpty().split(' ').filter { it.isNotEmpty() }

    fun isOn(context: Context) = file(context) != null
    fun auto(context: Context) = prefs(context).getBoolean(AUTO, true)
    fun setAuto(context: Context, on: Boolean) = prefs(context).edit().putBoolean(AUTO, on).apply()

    /** The device and the time of the copy that this one is up to date with. */
    fun last(context: Context): Pair<String, Long>? =
        prefs(context).run { getString(DEVICE, null)?.let { it to getLong(TIME, 0) } }

    /** Who keeps the file. Null when it is this very device, which is no cloud. */
    fun service(context: Context): String? {
        val who = file(context)?.authority ?: return null
        return when {
            who.startsWith("com.google.android.apps.docs") -> "Google Drive"
            who.startsWith("com.microsoft.skydrive") -> "OneDrive"
            who.startsWith("com.dropbox") -> "Dropbox"
            who.startsWith("com.android.") -> null
            else -> runCatching {
                val pm = context.packageManager
                pm.resolveContentProvider(who, 0)!!.applicationInfo.loadLabel(pm).toString()
            }.getOrDefault(who)
        }
    }

    fun deviceName(context: Context): String =
        Settings.Global.getString(context.contentResolver, "device_name")?.trim()?.ifEmpty { null } ?: Build.MODEL

    /** Starts using [file], new or of another device. It stays only if it can be used. */
    fun use(context: Context, file: Uri, done: (Answer) -> Unit) {
        val app = context.applicationContext
        try {
            app.contentResolver.takePersistableUriPermission(file, GRANT)
        } catch (e: SecurityException) {
            return done(Answer.Failed(Why.NO_PERMISSION))
        }
        val old = file(app)
        synchronized(lock) {
            turn++
            prefs(app).edit().putString(FILE, file.toString()).remove(MARKS).remove(DIGEST).remove(SENDING).remove(DEVICE).remove(TIME).commit()
        }
        if (old != null && old != file) release(app, old)
        sync(app) { answer ->
            if (answer is Answer.Failed && file(app) == file) stop(app)
            done(answer)
        }
    }

    /** The file stays in the cloud. */
    fun stop(context: Context) {
        synchronized(lock) {
            turn++
            file(context)?.let { release(context, it) }
            prefs(context).edit().remove(FILE).remove(MARKS).remove(DIGEST).remove(SENDING).remove(DEVICE).remove(TIME).commit()
        }
        failed = null
        context.getSystemService(JobScheduler::class.java).cancel(JOB)
    }

    private fun release(context: Context, file: Uri) {
        runCatching { context.contentResolver.releasePersistableUriPermission(file, GRANT) }
    }

    /** Looks at the cloud and sends what is here if it goes on from that. The rest is for the player. */
    fun sync(context: Context, done: (Answer) -> Unit) {
        val app = context.applicationContext
        busy = true
        worker.execute {
            val answer = guarded { syncNow(app) }
            busy = false
            main.post { done(answer) }
        }
    }

    private fun guarded(what: () -> Answer): Answer {
        val answer = try {
            what()
        } catch (e: SecurityException) {
            Answer.Failed(Why.NO_PERMISSION)
        } catch (e: DsnesBackup.BackupError) {
            Answer.Failed(if (e.code == "newer_format") Why.NEWER else if (e.code == "failed") Why.NO_ANSWER else Why.NOT_OURS)
        } catch (e: Exception) {  // what a provider may throw is its own business
            Log.w(TAG, "sync: ${e.javaClass.simpleName}")
            Answer.Failed(Why.NO_ANSWER)
        }
        failed = (answer as? Answer.Failed)?.why
        return answer
    }

    private fun syncNow(app: Context): Answer {
        val file = file(app) ?: return Answer.Fine(false)
        val mine: List<String>
        val then: Int
        synchronized(lock) {
            then = turn
            mine = marks(app)
        }
        val there = readCloud(app, file, known = mine.isNotEmpty())
        val here = local(app)
        if (there != null && (there.digest == here.digest || there.lineage[0] == prefs(app).getString(SENDING, null))) {
            // It arrived, though this app was closed before knowing.
            if (there.lineage[0] != mine.firstOrNull()) commit(app, then, there.lineage, there.digest, there.device, there.time)
            if (there.digest == here.digest) return Answer.Fine(false)
        }
        val now = marks(app)
        return when (CloudCopy.next(now, here.digest != prefs(app).getString(DIGEST, null), here.hasGame, there?.lineage)) {
            CloudCopy.Next.SAME -> Answer.Fine(false)
            CloudCopy.Next.OFFER -> Answer.Offer(there!!)
            CloudCopy.Next.ASK -> Answer.Ask(here, there!!)
            CloudCopy.Next.SEND -> send(app, file, then, here, now)
        }
    }

    private fun send(app: Context, file: Uri, then: Int, here: CloudCopy, mine: List<String>, there: List<String> = emptyList()): Answer {
        val again = there.isEmpty() && mine.isNotEmpty() && here.digest == prefs(app).getString(DIGEST, null)
        val lineage = if (again) mine else CloudCopy.after(UUID.randomUUID().toString().take(13), mine, there)
        val device = deviceName(app)
        val bytes = pack(app, lineage)
        val copy = CloudCopy.of(bytes)
        synchronized(lock) {
            if (turn != then) return Answer.Fine(false)
            prefs(app).edit().putString(SENDING, lineage[0]).commit()
        }
        write(app, file, bytes)
        commit(app, then, lineage, copy.digest, device, copy.time)
        return Answer.Fine(true)
    }

    private fun commit(app: Context, then: Int, lineage: List<String>, digest: String, device: String, time: Long) {
        synchronized(lock) {
            if (turn != then) return
            prefs(app).edit().putString(MARKS, lineage.joinToString(" ")).putString(DIGEST, digest).putString(DEVICE, device).putLong(TIME, time)
                .remove(SENDING).commit()
        }
    }

    /** The player goes on with what is here, and [there] is kept. */
    fun keepMine(context: Context, there: CloudCopy, done: (Answer) -> Unit) {
        val app = context.applicationContext
        busy = true
        worker.execute {
            val answer = guarded {
                val file = file(app) ?: return@guarded Answer.Fine(false)
                val then = synchronized(lock) { turn }
                val now = readCloud(app, file, known = true)
                // Another one has arrived while the player was choosing.
                if (now != null && now.lineage[0] != there.lineage[0]) return@guarded syncNow(app)
                keep(app, there.file)
                send(app, file, then, local(app), marks(app), there.lineage)
            }
            busy = false
            main.post { done(answer) }
        }
    }

    /**
     * Puts [copy] in the place of what is here, which is kept, and starts the app again. With the
     * game already closed. [fromCloud] false: a previous one, which will be sent as something new.
     */
    fun take(context: Context, copy: CloudCopy, fromCloud: Boolean, failed: () -> Unit) {
        val app = context.applicationContext
        DsnesBackup.alone {
            try {
                synchronized(lock) {
                    turn++
                    val here = local(app)
                    if (here.hasGame && here.digest != copy.digest) keep(app, here.file)
                    DsnesBackup.replacePlayed(app, copy.entries)
                    copy.language?.let { RudraVersions(app).restored(it) }
                    if (fromCloud) commit(app, turn, copy.lineage, copy.digest, copy.device, copy.time)
                }
            } catch (e: IOException) {
                Log.w(TAG, "take: ${e.javaClass.simpleName}")
                main.post(failed)
            }
            main.post { RestartActivity.restart(app) }
        }
    }

    // ---- when leaving the game ----

    /**
     * Sends what has been played. At once, and also as a job of Android: it waits for a network,
     * and goes on if the app is closed before it ends.
     */
    fun leave(context: Context, done: (Answer) -> Unit = {}) {
        val app = context.applicationContext
        if (!isOn(app) || !auto(app)) return
        val jobs = app.getSystemService(JobScheduler::class.java)
        runCatching {
            jobs.schedule(
                JobInfo.Builder(JOB, ComponentName(app, CloudJob::class.java)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setMinimumLatency(5_000).build(),
            )
        }.onFailure { Log.w(TAG, "job: ${it.javaClass.simpleName}") }
        sync(app) { answer ->
            if (answer !is Answer.Failed) jobs.cancel(JOB)
            done(answer)
        }
    }

    // ---- what is here ----

    private val moments = HashMap<String, Moment>()

    /** What is being played now, in [language]: goes with the next copy. */
    fun playing(context: Context, language: String, moment: Moment) {
        if (moment.party.isEmpty() || moments.put(language, moment) == moment) return
        prefs(context).edit().putString("moment.$language", moment.toJson().toString()).apply()
    }

    private fun about(app: Context, lineage: List<String>): JSONObject {
        val language = RudraVersions(app).playing.orEmpty()
        val moment = prefs(app).getString("moment.$language", null)
        // When it was last played, which is what the player remembers, not when it is sent.
        val played = File(app.filesDir, "emu").walk().filter { it.isFile && (it.extension == "srm" || DsnesBackup.isState(it.name)) }.maxOfOrNull { it.lastModified() }
        return JSONObject().put("lineage", JSONArray(lineage)).put("device", deviceName(app)).put("language", language)
            .put("moment", moment?.let(::JSONObject) ?: Moment().toJson()).put("created", played ?: System.currentTimeMillis())
    }

    private fun pack(app: Context, lineage: List<String>) =
        DsnesBackup.seal(DsnesBackup.buildZip(app, Updates.installed(app), about(app, lineage)).first, null)

    private fun local(app: Context) = CloudCopy.of(pack(app, marks(app)))

    // ---- those that were replaced ----

    /** Neither in Android's own backup, which has a limit, nor in the cloud. */
    private fun shelf(app: Context) = File(app.noBackupFilesDir, "previous").apply { mkdirs() }

    fun hasPrevious(context: Context) = shelf(context).list().orEmpty().any { it.endsWith(".rudras") }

    private fun keep(app: Context, bytes: ByteArray) {
        val dir = shelf(app)
        val file = File(dir, "${System.currentTimeMillis()}.rudras")
        val temp = File(dir, "${file.name}.tmp")
        temp.writeBytes(bytes)
        if (!temp.renameTo(file)) throw IOException("keep")
        dir.listFiles { f -> f.name.endsWith(".rudras") }.orEmpty().sortedByDescending { it.name }.drop(KEPT).forEach { it.delete() }
    }

    /** The last one first. */
    fun previous(context: Context, done: (List<CloudCopy>) -> Unit) {
        val app = context.applicationContext
        DsnesBackup.alone {
            val all = shelf(app).listFiles { f -> f.name.endsWith(".rudras") }.orEmpty().sortedByDescending { it.name }
                .mapNotNull { f -> runCatching { CloudCopy.of(f.readBytes()) }.getOrNull() }
            main.post { done(all) }
        }
    }

    // ---- the file ----

    /** Null when it is empty. [known]: it has been used from here, so if it is broken it was half written. */
    private fun readCloud(app: Context, file: Uri, known: Boolean): CloudCopy? {
        runCatching { app.contentResolver.refresh(file, null, null) }  // what it has may be old
        val bytes = withTime { signal ->
            val from = app.contentResolver.openFileDescriptor(file, "r", signal) ?: throw FileNotFoundException()
            DsnesBackup.read(ParcelFileDescriptor.AutoCloseInputStream(from))
        }
        if (bytes.isEmpty()) return null
        return try {
            CloudCopy.of(bytes)
        } catch (e: DsnesBackup.BackupError) {
            if (known && e.code != "newer_format" && DsnesBackup.isBackup(bytes)) null else throw e
        }
    }

    private fun write(app: Context, file: Uri, bytes: ByteArray) {
        var problem: Exception? = null
        // Not every cloud knows them all; a longer old file under a new one does no harm to a ZIP.
        for (mode in listOf("wt", "rwt", "w")) {
            try {
                return withTime { signal ->
                    val to = app.contentResolver.openFileDescriptor(file, mode, signal) ?: throw FileNotFoundException()
                    ParcelFileDescriptor.AutoCloseOutputStream(to).use { it.write(bytes) }
                }
            } catch (e: FileNotFoundException) {
                problem = e
            } catch (e: IllegalArgumentException) {
                problem = e
            } catch (e: UnsupportedOperationException) {
                problem = e
            }
        }
        throw problem!!
    }

    private fun <T> withTime(what: (CancellationSignal) -> T): T {
        val signal = CancellationSignal()
        val stop = Runnable { signal.cancel() }
        main.postDelayed(stop, OPEN_MS)
        try {
            return what(signal)
        } finally {
            main.removeCallbacks(stop)
        }
    }
}

/** See [Cloud.leave]. */
class CloudJob : JobService() {
    override fun onStartJob(job: JobParameters): Boolean {
        Cloud.sync(this) { jobFinished(job, it is Cloud.Answer.Failed && it.why == Cloud.Why.NO_ANSWER) }
        return true
    }

    override fun onStopJob(job: JobParameters) = true
}
