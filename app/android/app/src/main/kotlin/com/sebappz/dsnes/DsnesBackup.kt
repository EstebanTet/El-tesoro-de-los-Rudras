package com.sebappz.dsnes

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Backups of the player's data to a `.rudras` file outside the app, so it
 * survives uninstalling: battery saves and save states of the built-in
 * emulator, and the settings (GetStorage containers). The RetroAchievements
 * key ([SecretStore]) is never included, and the ROM folder grant has to
 * be given again after a restore (Android ties it to the install).
 *
 * File: "DSNESBK" + format byte + flag byte (0 plain, 1 password), then a ZIP
 * (manifest.json, settings/<name>.gs, saves/<file>, states/<file>, maps/<file>). With a
 * password the ZIP is AES-256-GCM encrypted with a PBKDF2-HMAC-SHA256 key:
 * salt (16) and IV (12) follow the flag. The marks and the format are DSnes's, so backups made
 * with earlier versions of this app still open; a
 * password is what keeps others from reading it (the code is open source).
 */
object DsnesBackup {
    private const val TAG = "DSnesBackup"
    private val MAGIC = "DSNESBK".toByteArray(Charsets.US_ASCII)
    private const val FORMAT = 1
    private const val ITERATIONS = 210_000
    private const val MAX_BYTES = 256L * 1024 * 1024
    private const val PREFS = "dsnes_backup"
    private const val AUTO_NAME = "Rudras-auto.rudras"

    private val main by lazy { Handler(Looper.getMainLooper()) }

    /** One thing at a time: a restore waits for the copy of leaving the game to be whole. */
    private val disk = Executors.newSingleThreadExecutor()

    private fun dirs(context: Context) = mapOf(
        "saves" to File(context.filesDir, "emu/saves"),
        "states" to File(context.filesDir, "emu/states"),
        "maps" to File(context.filesDir, "emu/maps"),  // with the dialogues and the reserve of things
    )

    /** GetStorage files: <container>.gs in path_provider's documents dir (app_flutter). */
    private fun settingsDir(context: Context) = context.getDir("flutter", Context.MODE_PRIVATE)

    /** Safe single file name (no folders, no "..") or null. */
    private fun safeName(name: String): String? =
        name.takeIf { it.isNotEmpty() && !it.contains('/') && !it.contains('\\') && it != "." && it != ".." }

    /** What is done here waits for the copies and restores before it. */
    fun alone(what: () -> Unit) = disk.execute(what)

    /**
     * The ZIP of everything, and what it holds. With [about], which goes in the manifest, it is
     * only what is played, without the settings: see [CloudCopy].
     */
    fun buildZip(context: Context, appVersion: String?, about: JSONObject? = null): Pair<ByteArray, Map<String, Int>> {
        val out = ByteArrayOutputStream()
        val times = JSONObject()
        val counts = mutableMapOf("saves" to 0, "states" to 0, "maps" to 0, "settings" to 0)
        ZipOutputStream(out).use { zip ->
            fun put(path: String, bytes: ByteArray) {
                zip.putNextEntry(ZipEntry(path))
                zip.write(bytes)
                zip.closeEntry()
            }
            if (about == null) settingsDir(context).listFiles { f -> f.isFile && f.name.endsWith(".gs") }?.forEach {
                put("settings/${it.name}", it.readBytes())
                counts["settings"] = counts.getValue("settings") + 1
            }
            for ((kind, dir) in dirs(context)) {
                dir.listFiles { f -> f.isFile && !f.name.endsWith(HALF) }?.forEach {
                    times.put("$kind/${it.name}", it.lastModified())
                    put("$kind/${it.name}", it.readBytes())
                    counts[kind] = counts.getValue(kind) + 1
                }
            }
            val manifest = JSONObject()
                .put("format", FORMAT)
                .put("app", "DSnes")
                .put("appVersion", appVersion ?: "")
                .put("created", System.currentTimeMillis())
                .put("saves", counts["saves"])
                .put("states", dirs(context).getValue("states").list().orEmpty().count(::isState))
                .put("settings", counts["settings"])
                .put("times", times)
            about?.keys()?.forEach { manifest.put(it, about.get(it)) }
            put("manifest.json", manifest.toString().toByteArray())
        }
        return out.toByteArray() to counts
    }

    private fun key(password: String, salt: ByteArray): SecretKeySpec {
        val spec = PBEKeySpec(password.toCharArray(), salt, ITERATIONS, 256)
        val bytes = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(spec).encoded
        spec.clearPassword()
        return SecretKeySpec(bytes, "AES")
    }

    /** Header plus the ZIP, encrypted when [password] is not empty. */
    fun seal(zip: ByteArray, password: String?): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(MAGIC)
        out.write(FORMAT)
        if (password.isNullOrEmpty()) {
            out.write(0)
            out.write(zip)
        } else {
            val rnd = SecureRandom()
            val salt = ByteArray(16).also(rnd::nextBytes)
            val iv = ByteArray(12).also(rnd::nextBytes)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key(password, salt), GCMParameterSpec(128, iv))
            cipher.updateAAD(MAGIC)
            out.write(1)
            out.write(salt)
            out.write(iv)
            out.write(cipher.doFinal(zip))
        }
        return out.toByteArray()
    }

    class BackupError(val code: String) : Exception(code)

    /** One the player can load: beside each there are its picture and the game's own save. */
    fun isState(name: String) = STATE.containsMatchIn(name)
    private val STATE = Regex("""\.(state\d+|auto\d+|exit)$""")

    fun isBackup(file: ByteArray) = file.size > MAGIC.size && file.copyOf(MAGIC.size).contentEquals(MAGIC)

    /**
     * The language the backup was played in. Each has its own saves: in any other it would
     * seem that nothing has come back.
     */
    fun language(entries: Map<String, ByteArray>): String? =
        entries["manifest.json"]?.let { runCatching { JSONObject(String(it)).optString("language") }.getOrNull() }?.ifEmpty { null }
            ?: entries["settings/GetStorage.gs"]?.let { PLAYED.find(String(it))?.groupValues?.get(1) }
            ?: entries.keys.filter { it.startsWith("states/") || it.startsWith("saves/") }
                .mapNotNull { NAMED.find(it)?.groupValues?.get(1) }.distinct().singleOrNull()
    private val PLAYED = Regex("""gameLanguage\\?":\\?"(\w+)""")
    private val NAMED = Regex("""\[(\w+)]""")

    /** Whether a sealed file needs a password; throws not_dsnes / newer_format. */
    fun isEncrypted(file: ByteArray): Boolean {
        if (file.size < MAGIC.size + 2 || !file.copyOfRange(0, MAGIC.size).contentEquals(MAGIC)) {
            throw BackupError("not_dsnes")
        }
        if (file[MAGIC.size].toInt() > FORMAT) throw BackupError("newer_format")
        return when (file[MAGIC.size + 1].toInt()) {
            0 -> false
            1 -> true
            else -> throw BackupError("not_dsnes")
        }
    }

    /** The ZIP inside a sealed file; throws needs_password / bad_password. */
    fun open(file: ByteArray, password: String?): ByteArray {
        val start = MAGIC.size + 2
        if (!isEncrypted(file)) return file.copyOfRange(start, file.size)
        if (password.isNullOrEmpty()) throw BackupError("needs_password")
        if (file.size < start + 28 + 16) throw BackupError("corrupt")
        val salt = file.copyOfRange(start, start + 16)
        val iv = file.copyOfRange(start + 16, start + 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(password, salt), GCMParameterSpec(128, iv))
        cipher.updateAAD(MAGIC)
        return try {
            cipher.doFinal(file, start + 28, file.size - start - 28)
        } catch (e: AEADBadTagException) {
            throw BackupError("bad_password")
        }
    }

    /** Entries by path, only the expected ones (no paths outside the four folders). */
    fun entries(zip: ByteArray): Map<String, ByteArray> {
        val map = mutableMapOf<String, ByteArray>()
        try {
            ZipInputStream(ByteArrayInputStream(zip)).use { z ->
                while (true) {
                    val e = z.nextEntry ?: break
                    if (e.isDirectory) continue
                    val parts = e.name.split('/')
                    val ok = when {
                        e.name == "manifest.json" -> true
                        parts.size == 2 && parts[0] in setOf("saves", "states", "maps", "settings") ->
                            safeName(parts[1]) != null &&
                                (parts[0] != "settings" || parts[1].endsWith(".gs"))
                        else -> false
                    }
                    if (ok) map[e.name] = z.readBytes()
                }
            }
        } catch (e: Exception) {
            throw BackupError("corrupt")
        }
        if ("manifest.json" !in map) throw BackupError("not_dsnes")
        return map
    }

    fun manifest(entries: Map<String, ByteArray>): JSONObject = try {
        JSONObject(String(entries.getValue("manifest.json"))).also {
            if (it.optString("app") != "DSnes") throw BackupError("not_dsnes")
            if (it.optInt("format") > FORMAT) throw BackupError("newer_format")
        }
    } catch (e: BackupError) {
        throw e
    } catch (e: Exception) {
        throw BackupError("corrupt")
    }

    /** The date each file had, which is what tells the states apart. Those of earlier versions do not say. */
    private fun time(entries: Map<String, ByteArray>): (String) -> Long? {
        val times = manifest(entries).optJSONObject("times")
        return { path -> times?.optLong(path)?.takeIf { it > 0 } }
    }

    /** Replaces the app's saves, states and settings with the backup's. */
    fun apply(context: Context, entries: Map<String, ByteArray>) {
        val time = time(entries)
        val targets = dirs(context) + ("settings" to settingsDir(context))
        for ((kind, dir) in targets) {
            val incoming = entries.filterKeys { it.startsWith("$kind/") }
            dir.mkdirs()
            // Settings are replaced as a whole; saves and states are
            // merged (a backup never deletes a newer game's save).
            // Those of the Linux app bring none: the ones here stay.
            if (kind == "settings" && incoming.isNotEmpty()) {
                dir.listFiles { f -> f.name.endsWith(".gs") || f.name.endsWith(".bak") }?.forEach { it.delete() }
            }
            for ((path, bytes) in incoming) {
                val name = safeName(path.substringAfter('/')) ?: continue
                File(dir, name).writeBytes(bytes)
                time(path)?.let(File(dir, name)::setLastModified)
            }
        }
        language(entries)?.let { RudraVersions(context).restored(it) }
    }

    /** Leaves here the saves, states and maps of [entries], and no others. */
    fun replacePlayed(context: Context, entries: Map<String, ByteArray>) {
        val time = time(entries)
        for ((kind, dir) in dirs(context)) {
            dir.mkdirs()
            val incoming = entries.filterKeys { it.startsWith("$kind/") }.mapKeys { it.key.substringAfter('/') }
            for ((name, bytes) in incoming) {
                val half = File(dir, "${safeName(name) ?: continue}$HALF")
                half.writeBytes(bytes)
                time("$kind/$name")?.let(half::setLastModified)
                if (!half.renameTo(File(dir, name))) throw java.io.IOException("rename")
            }
            dir.listFiles { f -> f.isFile && f.name !in incoming }?.forEach { it.delete() }
        }
    }

    /** Files that are being written, here and in dsnes_emu.cpp. */
    private const val HALF = ".tmp"

    /** Restores [entries] with the game already closed, and starts the app again. */
    fun applyAndRestart(context: Context, entries: Map<String, ByteArray>, failed: () -> Unit) = disk.execute {
        try {
            apply(context, entries)
        } catch (e: java.io.IOException) {
            Log.w(TAG, "restore failed: ${e.javaClass.simpleName}")
            main.post(failed)
        }
        main.post { RestartActivity.restart(context) }
    }

    fun read(context: Context, uri: Uri): ByteArray =
        read(context.contentResolver.openInputStream(uri) ?: throw BackupError("failed"))

    /** All of [from], which is closed. */
    fun read(from: java.io.InputStream): ByteArray = from.use { input ->
        val out = ByteArrayOutputStream()
        val buf = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val n = input.read(buf)
            if (n < 0) break
            total += n
            if (total > MAX_BYTES) throw BackupError("corrupt")
            out.write(buf, 0, n)
        }
        out.toByteArray()
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun autoFolder(context: Context): String? = prefs(context).getString("autoFolder", null)

    /** The folder of the automatic backup, to show it; null when it is off. */
    fun autoLabel(context: Context): String? = autoFolder(context)?.let {
        runCatching { DocumentsContract.getTreeDocumentId(Uri.parse(it)).substringAfter(':') }.getOrNull()?.ifEmpty { "/" }
    }

    /** What is in the folder may be from before uninstalling: see [setAside]. */
    fun autoOn(context: Context, tree: Uri) {
        context.contentResolver.takePersistableUriPermission(tree, GRANT)
        prefs(context).edit().putString("autoFolder", tree.toString()).remove("autoLast").apply()
        autoBackup(context)
    }

    fun autoOff(context: Context) {
        autoFolder(context)?.let { runCatching { context.contentResolver.releasePersistableUriPermission(Uri.parse(it), GRANT) } }
        prefs(context).edit().remove("autoFolder").remove("autoLast").apply()
    }
    private const val GRANT = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION

    fun exportName() = "Rudras-${SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())}.rudras"

    /** Everything to [to]; [done] says on the main thread whether it could. */
    fun export(context: Context, to: Uri, done: (Boolean) -> Unit) = disk.execute {
        val ok = runCatching {
            val bytes = seal(buildZip(context, Updates.installed(context)).first, null)
            (context.contentResolver.openOutputStream(to, "wt") ?: throw java.io.IOException("open")).use { it.write(bytes) }
        }.onFailure { Log.w(TAG, "export failed: ${it.javaClass.simpleName}") }.isSuccess
        main.post { done(ok) }
    }

    /**
     * Writes [AUTO_NAME] (no password) to the folder the player chose, if
     * any. Called after the built-in emulator stops or saves a state.
     * Runs on a background thread; failures are only logged.
     */
    fun autoBackup(context: Context) {
        val folder = autoFolder(context) ?: return
        val app = context.applicationContext
        disk.execute {
            try {
                val version = app.packageManager.getPackageInfo(app.packageName, 0).versionName
                val bytes = seal(buildZip(app, version).first, null)
                val tree = Uri.parse(folder)
                var there = findChild(app, tree, AUTO_NAME)
                if (there != null && prefs(app).getLong("autoLast", 0L) == 0L) {
                    setAside(app, tree, there)
                    there = null
                }
                val target = there ?: create(app, tree, AUTO_NAME) ?: return@execute
                app.contentResolver.openOutputStream(target, "wt")?.use { it.write(bytes) }
                prefs(app).edit().putLong("autoLast", System.currentTimeMillis()).apply()
            } catch (e: Exception) {
                Log.w(TAG, "auto backup failed: ${e.javaClass.simpleName}")
            }
        }
    }

    private fun create(context: Context, tree: Uri, name: String): Uri? = DocumentsContract.createDocument(
        context.contentResolver,
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)),
        "application/octet-stream",
        name,
    )

    /**
     * A backup this install has not made, as those from before uninstalling: it may be the
     * only one of those saves, so it stays under another name. If it cannot, this throws and
     * nothing is written.
     */
    private fun setAside(context: Context, tree: Uri, old: Uri) {
        val name = "Rudras-anterior-${SimpleDateFormat("yyyy-MM-dd-HHmmss", Locale.US).format(Date())}.rudras"
        val renamed = runCatching { DocumentsContract.renameDocument(context.contentResolver, old, name) }
        if (renamed.isSuccess) return
        val bytes = read(context, old)  // not every folder can rename
        val copy = create(context, tree, name) ?: throw java.io.IOException("copy")
        (context.contentResolver.openOutputStream(copy, "wt") ?: throw java.io.IOException("copy")).use { it.write(bytes) }
        if (!read(context, copy).contentEquals(bytes)) throw java.io.IOException("copy")
        DocumentsContract.deleteDocument(context.contentResolver, old)
    }

    private fun findChild(context: Context, tree: Uri, name: String): Uri? {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        context.contentResolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(1) == name) return DocumentsContract.buildDocumentUriUsingTree(tree, c.getString(0))
            }
        }
        return null
    }
}
