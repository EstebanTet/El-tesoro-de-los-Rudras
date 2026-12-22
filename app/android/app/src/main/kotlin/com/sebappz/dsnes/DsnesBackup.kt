package com.sebappz.dsnes

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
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
 *
 * Channel `com.sebappz.dsnes/backup`.
 */
class DsnesBackup(private val activity: Activity) {
    companion object {
        const val REQUEST_EXPORT = 4203
        const val REQUEST_IMPORT = 4204
        const val REQUEST_AUTO_FOLDER = 4205
        private const val TAG = "DSnesBackup"
        private val MAGIC = "DSNESBK".toByteArray(Charsets.US_ASCII)
        private const val FORMAT = 1
        private const val ITERATIONS = 210_000
        private const val MAX_BYTES = 256L * 1024 * 1024
        private const val PREFS = "dsnes_backup"
        private const val AUTO_NAME = "Rudras-auto.rudras"

        private val main by lazy { Handler(Looper.getMainLooper()) }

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

        /** The ZIP of everything, and what it holds. */
        fun buildZip(context: Context, appVersion: String?): Pair<ByteArray, Map<String, Int>> {
            val out = ByteArrayOutputStream()
            val counts = mutableMapOf("saves" to 0, "states" to 0, "maps" to 0, "settings" to 0)
            ZipOutputStream(out).use { zip ->
                fun put(path: String, bytes: ByteArray) {
                    zip.putNextEntry(ZipEntry(path))
                    zip.write(bytes)
                    zip.closeEntry()
                }
                settingsDir(context).listFiles { f -> f.isFile && f.name.endsWith(".gs") }?.forEach {
                    put("settings/${it.name}", it.readBytes())
                    counts["settings"] = counts.getValue("settings") + 1
                }
                for ((kind, dir) in dirs(context)) {
                    dir.listFiles { f -> f.isFile }?.forEach {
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
                    .put("states", counts["states"])
                    .put("settings", counts["settings"])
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

        /** Replaces the app's saves, states and settings with the backup's. */
        fun apply(context: Context, entries: Map<String, ByteArray>) {
            val targets = dirs(context) + ("settings" to settingsDir(context))
            for ((kind, dir) in targets) {
                val incoming = entries.filterKeys { it.startsWith("$kind/") }
                dir.mkdirs()
                // Settings are replaced as a whole; saves and states are
                // merged (a backup never deletes a newer game's save).
                if (kind == "settings") {
                    dir.listFiles { f -> f.name.endsWith(".gs") || f.name.endsWith(".bak") }?.forEach { it.delete() }
                }
                for ((path, bytes) in incoming) {
                    val name = safeName(path.substringAfter('/')) ?: continue
                    File(dir, name).writeBytes(bytes)
                }
            }
        }

        private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        fun autoFolder(context: Context): String? = prefs(context).getString("autoFolder", null)

        /**
         * Writes [AUTO_NAME] (no password) to the folder the player chose, if
         * any. Called after the built-in emulator stops or saves a state.
         * Runs on a background thread; failures are only logged.
         */
        fun autoBackup(context: Context) {
            val folder = autoFolder(context) ?: return
            val app = context.applicationContext
            Thread {
                try {
                    val version = app.packageManager.getPackageInfo(app.packageName, 0).versionName
                    val bytes = seal(buildZip(app, version).first, null)
                    val tree = Uri.parse(folder)
                    val target = findChild(app, tree, AUTO_NAME) ?: DocumentsContract.createDocument(
                        app.contentResolver,
                        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree)),
                        "application/octet-stream",
                        AUTO_NAME,
                    ) ?: return@Thread
                    app.contentResolver.openOutputStream(target, "wt")?.use { it.write(bytes) }
                    prefs(app).edit().putLong("autoLast", System.currentTimeMillis()).apply()
                } catch (e: Exception) {
                    Log.w(TAG, "auto backup failed: ${e.javaClass.simpleName}")
                }
            }.start()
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

    private var pending: MethodChannel.Result? = null
    private var exportPassword: String? = null

    private fun version(): String? = activity.packageManager.getPackageInfo(activity.packageName, 0).versionName

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: BackupError) {
                main.post { result.error(e.code, null, null) }
            } catch (e: Exception) {
                Log.w(TAG, "backup failed: ${e.javaClass.simpleName}")
                main.post { result.error("failed", null, null) }
            }
        }.start()
    }

    private fun readUri(uri: Uri): ByteArray {
        val bytes = activity.contentResolver.openInputStream(uri)?.use { input ->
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
        return bytes ?: throw BackupError("failed")
    }

    private fun start(result: MethodChannel.Result, intent: Intent, request: Int) {
        pending?.success(null)
        pending = result
        activity.startActivityForResult(intent, request)
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "export" -> {
                exportPassword = call.argument<String>("password")
                val stamp = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
                start(
                    result,
                    Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("application/octet-stream")
                        .putExtra(Intent.EXTRA_TITLE, "Rudras-$stamp.rudras"),
                    REQUEST_EXPORT,
                )
            }
            "pickImport" -> start(
                result,
                Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*"),
                REQUEST_IMPORT,
            )
            "inspect" -> {
                val uri = call.argument<String>("uri") ?: return result.error("failed", null, null)
                val password = call.argument<String>("password")
                background(result) {
                    val m = manifest(entries(open(readUri(Uri.parse(uri)), password)))
                    mapOf(
                        "appVersion" to m.optString("appVersion"),
                        "created" to m.optLong("created"),
                        "saves" to m.optInt("saves"),
                        "states" to m.optInt("states"),
                        "settings" to m.optInt("settings"),
                    )
                }
            }
            "restore" -> {
                val uri = call.argument<String>("uri") ?: return result.error("failed", null, null)
                val password = call.argument<String>("password")
                background(result) {
                    val e = entries(open(readUri(Uri.parse(uri)), password))
                    manifest(e)
                    apply(activity, e)
                    null
                }
            }
            "restart" -> {
                result.success(null)
                restart()
            }
            "autoFolder" -> result.success(
                mapOf(
                    "uri" to autoFolder(activity),
                    "last" to prefs(activity).getLong("autoLast", 0L).takeIf { it > 0 },
                ),
            )
            "pickAutoFolder" -> start(
                result,
                Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                        Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                ),
                REQUEST_AUTO_FOLDER,
            )
            "clearAutoFolder" -> {
                autoFolder(activity)?.let { old ->
                    runCatching {
                        activity.contentResolver.releasePersistableUriPermission(
                            Uri.parse(old),
                            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                        )
                    }
                }
                prefs(activity).edit().remove("autoFolder").remove("autoLast").apply()
                result.success(null)
            }
            "autoBackupNow" -> {
                autoBackup(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** From MainActivity.onActivityResult; true when the request was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode !in setOf(REQUEST_EXPORT, REQUEST_IMPORT, REQUEST_AUTO_FOLDER)) return false
        val r = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            r.success(null)
            return true
        }
        when (requestCode) {
            REQUEST_EXPORT -> {
                val password = exportPassword
                exportPassword = null
                background(r) {
                    val (zip, counts) = buildZip(activity, version())
                    val bytes = seal(zip, password)
                    activity.contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                        ?: throw BackupError("failed")
                    counts
                }
            }
            REQUEST_IMPORT -> r.success(uri.toString())
            REQUEST_AUTO_FOLDER -> {
                activity.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                )
                prefs(activity).edit().putString("autoFolder", uri.toString()).apply()
                autoBackup(activity)
                r.success(DocumentsContract.getTreeDocumentId(uri).substringAfter(':'))
            }
        }
        return true
    }

    /** Starts the app again so every engine reads the restored settings. */
    private fun restart() {
        BottomScreenService.stop(activity)
        BottomScreenController.hide()
        RestartActivity.restart(activity)
    }
}
