package com.sebappz.dsnes

import android.app.Activity
import android.app.ActivityOptions
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.Settings
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/**
 * Game library for the top screen: pick a ROM folder (Storage Access
 * Framework), scan it, read cover images, and launch a game in RetroArch.
 *
 * RetroArch launch contract, checked in RetroArch v1.22.2
 * (pkg/android/phoenix: MainMenuActivity.startRetroActivity and
 * RetroActivityFuture):
 *  - explicit intent to com.retroarch.browser.retroactivity.RetroActivityFuture
 *    in one of the packages com.retroarch / .aarch64 / .ra32;
 *  - extras ROM (filesystem path, not a content:// URI), LIBRETRO (core .so
 *    path, default dir <dataDir>/cores/), CONFIGFILE, IME, DATADIR, APK,
 *    SDCARD, EXTERNAL;
 *  - if RetroArch is already running other content, onNewIntent() calls
 *    finish() + System.exit(0) "and lets the launcher restart" it, so the
 *    launch is sent again after a short delay (same content = no-op).
 */
class LibraryBridge(private val activity: Activity) {

    companion object {
        const val REQUEST_PICK_FOLDER = 4201
        const val REQUEST_PICK_IMAGE = 4210
        /** Largest picked cover image read into memory. */
        private const val MAX_IMAGE_BYTES = 20 * 1024 * 1024
        private const val TAG = "DSnesLibrary"
        private val ROM_EXTENSIONS = RomFile.EXTENSIONS
        private val IMAGE_EXTENSIONS = setOf("png", "jpg", "jpeg", "webp")
        private val ROM_IN_ZIP = RomFile.IN_ZIP
        /** Soft patches RetroArch applies when named like the content. */
        private val PATCH_EXTENSIONS = setOf("ips", "bps", "ups")
        private const val MAX_DEPTH = 3
        private val NOT_A_ROM = mapOf<String, Any?>("error" to "open_not_rom")
        val RETROARCH_PACKAGES = listOf("com.retroarch", "com.retroarch.aarch64", "com.retroarch.ra32")
        private const val EXTERNAL_STORAGE_AUTHORITY = "com.android.externalstorage.documents"
        private const val RETRO_ACTIVITY = "com.retroarch.browser.retroactivity.RetroActivityFuture"
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPick: MethodChannel.Result? = null
    private var pendingImage: MethodChannel.Result? = null

    /** ROM another app asked to open; Dart takes it with `takeOpenedRom`. */
    @Volatile
    private var pendingOpen: Uri? = null

    fun openRom(uri: Uri) {
        pendingOpen = uri
    }

    /** The same fields a library scan gives for a ROM, for one the library does not list. */
    private fun describeOpened(uri: Uri): Map<String, Any?> {
        val name = OpenedFile.displayName(activity, uri) ?: return NOT_A_ROM
        if (!RomFile.isSupportedName(name)) return NOT_A_ROM
        val ext = RomFile.extension(name)
        val innerName = if (ext == "zip") OpenedFile.zipRomName(activity, uri) ?: return NOT_A_ROM else null
        val size = try {
            activity.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } ?: 0L
        } catch (e: Exception) {
            0L
        }
        return mapOf(
            "name" to name,
            "ext" to ext,
            "uri" to uri.toString(),
            "path" to openedPath(uri),
            "size" to size,
            "innerName" to innerName,
        )
    }

    /** The file's path, which RetroArch needs: known for a file URI and for a document on the device's storage. */
    private fun openedPath(uri: Uri): String? = when {
        uri.scheme == "file" -> uri.path
        uri.authority == EXTERNAL_STORAGE_AUTHORITY -> try {
            docIdToPath(DocumentsContract.getDocumentId(uri))
        } catch (e: IllegalArgumentException) {
            null
        }
        else -> null
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFolder" -> pickFolder(result)
            "pickImage" -> pickImage(result)
            "scanFolder" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                background(result) { scan(Uri.parse(uri)) }
            }
            "readBytes" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                background(result) {
                    activity.contentResolver.openInputStream(Uri.parse(uri))?.use { it.readBytes() }
                }
            }
            "hashRom" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                val zip = call.argument<Boolean>("zip") ?: false
                background(result) { hashRom(Uri.parse(uri), zip) }
            }
            "stayInLibrary" -> {
                result.success(MainActivity.stayInLibrary)
                MainActivity.stayInLibrary = false
            }
            "hasOpenedRom" -> result.success(pendingOpen != null)
            "takeOpenedRom" -> background(result) {
                val uri = pendingOpen
                pendingOpen = null
                uri?.let { describeOpened(it) }
            }
            "retroArchPackages" -> result.success(installedRetroArch())
            "launch" -> {
                val error = launch(call)
                val uri = call.argument<String>("uri")
                if (error == null && uri != null) {
                    LastGame.remember(activity, uri, call.argument<Boolean>("zip") ?: false)
                }
                result.success(error)
            }
            "playInternal" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                val zip = call.argument<Boolean>("zip") ?: false
                val extras = Intent()
                    .putExtra(EmulatorActivity.EXTRA_ERROR_TEXT, call.argument<String>("errorText") ?: "")
                    .putExtra(EmulatorActivity.EXTRA_CONFIG, call.argument<String>("config"))
                    .putExtra(EmulatorActivity.EXTRA_SHOW_BOTTOM, call.argument<Boolean>("showBottom") ?: false)
                    .putExtra(EmulatorActivity.EXTRA_SHOW_STATS, call.argument<Boolean>("showStats") ?: false)
                    .putExtra(EmulatorActivity.EXTRA_PHONE_LAYOUT, call.argument<String>("phoneLayout"))
                    .putExtra(EmulatorActivity.EXTRA_INLINE_PANEL, call.argument<Boolean>("inlinePanel") ?: false)
                    .putExtra(EmulatorActivity.EXTRA_FF_VOLUME, call.argument<Int>("fastForwardVolume") ?: 100)
                    .putExtra(EmulatorActivity.EXTRA_TOUCH_DIAGONALS, call.argument<Boolean>("touchDiagonals") ?: true)
                    .putExtra(EmulatorActivity.EXTRA_GAME_TOP, (call.argument<Number>("gameTop") ?: -1).toFloat())
                    .putExtra(EmulatorActivity.EXTRA_PAD_TOP, (call.argument<Number>("padTop") ?: -1).toFloat())
                    .putExtra(EmulatorActivity.EXTRA_SHADER_BOTTOM, call.argument<Boolean>("shaderBottom") ?: true)
                    .putExtra(EmulatorActivity.EXTRA_TEXTS, android.os.Bundle().apply {
                        call.argument<Map<String, String>>("texts")?.forEach { (k, v) -> putString(k, v) }
                    })
                    .putExtra(EmulatorActivity.EXTRA_KEYS, android.os.Bundle().apply {
                        call.argument<Map<String, Int>>("keys")?.forEach { (k, v) -> putInt(k, v) }
                    })
                LastGame.remember(activity, uri, zip)
                val shader = call.argument<String>("shader")
                background(result) {
                    val picture = PictureMode(activity).startWith(shader)
                    extras.putExtra(EmulatorActivity.EXTRA_SHADER_ID, picture)
                    extras.putExtra(EmulatorActivity.EXTRA_SHADER, ShaderStore.resolve(activity, picture))
                    playInternal(Uri.parse(uri), zip, extras)
                }
            }
            else -> result.notImplemented()
        }
    }

    // ---- folder ----

    private fun pickFolder(result: MethodChannel.Result) {
        pendingPick?.success(null)
        pendingPick = result
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
        )
        activity.startActivityForResult(i, REQUEST_PICK_FOLDER)
    }

    // ---- cover image ----

    /** Opens the system picker for one image; returns its bytes, or null. */
    private fun pickImage(result: MethodChannel.Result) {
        pendingImage?.success(null)
        pendingImage = result
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
        activity.startActivityForResult(i, REQUEST_PICK_IMAGE)
    }

    /** From MainActivity.onActivityResult. */
    fun onImageResult(resultCode: Int, data: Intent?) {
        val r = pendingImage ?: return
        pendingImage = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            r.success(null)
            return
        }
        background(r) {
            activity.contentResolver.openInputStream(uri)?.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    if (out.size() > MAX_IMAGE_BYTES) throw IllegalStateException("image too large")
                }
                out.toByteArray()
            }
        }
    }

    /** From MainActivity.onActivityResult. */
    fun onPickResult(resultCode: Int, data: Intent?) {
        val r = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            r.success(null)
            return
        }
        activity.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val docId = DocumentsContract.getTreeDocumentId(uri)
        r.success(mapOf("uri" to uri.toString(), "path" to docIdToPath(docId), "label" to docId.substringAfter(':')))
    }

    /**
     * Maps an external-storage document id to a filesystem path RetroArch can
     * open: "primary:Roms/SNES" -> /storage/emulated/0/Roms/SNES,
     * "1234-ABCD:Roms" -> /storage/1234-ABCD/Roms. Other providers (cloud,
     * downloads) have no path: null.
     */
    private fun docIdToPath(docId: String): String? {
        val colon = docId.indexOf(':')
        if (colon < 0) return null
        val volume = docId.substring(0, colon)
        val rel = docId.substring(colon + 1)
        val root = if (volume.equals("primary", ignoreCase = true)) {
            Environment.getExternalStorageDirectory().absolutePath
        } else {
            "/storage/$volume"
        }
        return if (rel.isEmpty()) root else "$root/$rel"
    }

    // ---- scan ----

    private fun scan(tree: Uri): List<Map<String, Any?>> {
        val rootDoc = DocumentsContract.getTreeDocumentId(tree)
        val roms = mutableListOf<Map<String, Any?>>()
        val images = mutableMapOf<String, String>() // "<dir>/<basename lower>" -> uri
        val patches = mutableMapOf<String, MutableSet<String>>() // same key -> extensions
        val msu = mutableSetOf<String>() // same key, for "<base>.msu" (MSU-1 data file)
        walk(tree, rootDoc, 0) { docId, name, size ->
            val ext = name.substringAfterLast('.', "").lowercase()
            val base = name.substringBeforeLast('.')
            val dir = docId.substringBeforeLast('/', "")
            val uri = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
            if (RudraVersions.isPatchName(name) && size in 1..RudraVersions.MAX_PATCH_BYTES) keepRudraPatch(name, uri)
            when (ext) {
                in IMAGE_EXTENSIONS -> images["$dir/${base.lowercase()}"] = uri.toString()
                in PATCH_EXTENSIONS -> patches.getOrPut("$dir/${base.lowercase()}") { mutableSetOf() } += ext
                "msu" -> msu += "$dir/${base.lowercase()}"
                in ROM_EXTENSIONS -> roms += mutableMapOf(
                    "name" to name,
                    "ext" to ext,
                    "uri" to uri.toString(),
                    "path" to docIdToPath(docId),
                    "size" to size,
                    "innerName" to if (ext == "zip") OpenedFile.zipRomName(activity, uri) else null,
                    "dir" to dir,
                )
            }
        }
        // Files next to the ROM with the same base name: cover ("Game.png"),
        // soft patches ("Game.bps"), MSU-1 data ("Game.msu").
        return roms.map { r ->
            val key = "${r["dir"]}/${(r["name"] as String).substringBeforeLast('.').lowercase()}"
            (r as MutableMap).apply {
                put("localCoverUri", images[key])
                put("patches", patches[key]?.sorted() ?: emptyList<String>())
                put("msu1", key in msu)
                remove("dir")
            }
        }
    }

    /** Translations of Rudra no Hihou in the ROM folder, for the language choice. */
    private fun keepRudraPatch(name: String, uri: Uri) {
        try {
            activity.contentResolver.openInputStream(uri)?.use { RudraVersions(activity).keepPatch(name, it.readBytes()) }
        } catch (e: Exception) {
            Log.w(TAG, "Could not read patch $name", e)
        }
    }

    private fun walk(tree: Uri, parentDoc: String, depth: Int, onFile: (String, String, Long) -> Unit) {
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentDoc)
        val cols = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE,
        )
        activity.contentResolver.query(children, cols, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0)
                val name = c.getString(1) ?: continue
                val mime = c.getString(2)
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) {
                    if (depth < MAX_DEPTH && !name.startsWith(".")) walk(tree, id, depth + 1, onFile)
                } else {
                    onFile(id, name, if (c.isNull(3)) 0L else c.getLong(3))
                }
            }
        }
    }

    /** Name of the first SNES ROM inside a zip (only local headers are read). */
    /** RetroAchievements hash (see [RomHash]); null when unreadable. */
    private fun hashRom(uri: Uri, zip: Boolean): String? = try {
        val cr = activity.contentResolver
        if (zip) {
            cr.openInputStream(uri)?.use { RomHash.snesInZip(it.buffered()) }
        } else {
            val size = cr.openFileDescriptor(uri, "r")?.use { it.statSize } ?: -1L
            if (size < 0) null else cr.openInputStream(uri)?.use { RomHash.snes(it.buffered(), size) }
        }
    } catch (e: Exception) {
        Log.w(TAG, "Could not hash $uri", e)
        null
    }

    // ---- RetroArch ----

    private fun installedRetroArch(): List<Map<String, String>> {
        val pm = activity.packageManager
        return RETROARCH_PACKAGES.mapNotNull { pkg ->
            try {
                val info = pm.getApplicationInfo(pkg, 0)
                mapOf("package" to pkg, "label" to pm.getApplicationLabel(info).toString())
            } catch (_: PackageManager.NameNotFoundException) {
                null
            }
        }
    }

    /** Returns null on success, or an error code (a Dart translation key). */
    private fun launch(call: MethodCall): String? {
        val rom = call.argument<String>("path") ?: return "launch_no_path"
        val pkg = call.argument<String>("package") ?: return "retroarch_not_installed"
        val core = call.argument<String>("core") ?: "snes9x"
        val info = try {
            activity.packageManager.getApplicationInfo(pkg, 0)
        } catch (_: PackageManager.NameNotFoundException) {
            return "retroarch_not_installed"
        }
        val sdcard = Environment.getExternalStorageDirectory().absolutePath
        val external = "$sdcard/Android/data/$pkg/files"
        val corePath = call.argument<String>("corePath")?.takeIf { it.isNotBlank() }
            ?: "${info.dataDir}/cores/${core}_libretro_android.so"
        val intent = Intent()
            .setComponent(ComponentName(pkg, RETRO_ACTIVITY))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("ROM", rom)
            .putExtra("LIBRETRO", corePath)
            .putExtra("CONFIGFILE", "$external/retroarch.cfg")
            .putExtra("IME", Settings.Secure.getString(activity.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD))
            .putExtra("DATADIR", info.dataDir)
            .putExtra("APK", info.sourceDir)
            .putExtra("SDCARD", sdcard)
            .putExtra("EXTERNAL", external)
        // RetroArch goes on the game display (the default one unless the
        // screens are swapped).
        val options = ActivityOptions.makeBasic()
            .setLaunchDisplayId(BottomScreenController.gameDisplayId(activity)).toBundle()
        return try {
            activity.startActivity(intent, options)
            // See the class comment: a RetroArch already running other content
            // exits on the first intent; the second one starts it again.
            main.postDelayed({
                try {
                    activity.startActivity(intent, options)
                } catch (e: Exception) {
                    Log.w(TAG, "Second launch failed", e)
                }
            }, 1500)
            null
        } catch (e: ActivityNotFoundException) {
            "retroarch_not_installed"
        } catch (e: SecurityException) {
            Log.e(TAG, "Launch refused", e)
            "launch_failed"
        }
    }

    // ---- In-app emulator (phase 5.0) ----

    /**
     * Copies the ROM (or the SNES ROM inside a zip) to the cache, since bsnes
     * opens content by file path, then starts [EmulatorActivity] on the top
     * display. Returns null on success, or an error code (a translation key).
     */
    private fun playInternal(uri: Uri, zip: Boolean, extras: Intent): String? {
        val dir = File(activity.cacheDir, "emu").apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val cr = activity.contentResolver
        val rom: File = try {
            if (zip) {
                cr.openInputStream(uri)?.use { input ->
                    ZipInputStream(input.buffered()).use { z ->
                        var out: File? = null
                        while (out == null) {
                            val e = z.nextEntry ?: break
                            val ext = e.name.substringAfterLast('.', "").lowercase()
                            if (e.isDirectory || ext !in ROM_IN_ZIP) continue
                            out = File(dir, e.name.substringAfterLast('/'))
                            out.outputStream().use { z.copyTo(it) }
                        }
                        out
                    }
                }
            } else {
                val name = (if (DocumentsContract.isDocumentUri(activity, uri)) {
                    DocumentsContract.getDocumentId(uri).substringAfterLast('/').substringAfterLast(':')
                } else {
                    OpenedFile.displayName(activity, uri).orEmpty()
                }).ifBlank { "game.sfc" }
                File(dir, name).also { f ->
                    cr.openInputStream(uri)?.use { input -> f.outputStream().use { input.copyTo(it) } }
                        ?: return "emu_copy_failed"
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Could not copy $uri", e)
            null
        } ?: return "emu_copy_failed"
        if (rom.length() == 0L) return "emu_copy_failed"
        val chosen = RudraVersions(activity).prepare(rom)

        val intent = Intent(activity, EmulatorActivity::class.java)
            .putExtras(extras)
            .putExtra(EmulatorActivity.EXTRA_ROM, chosen.absolutePath)
        // With the panel on the main display the game goes on the other one:
        // in its own task (see its taskAffinity), or Android moves DSnes there
        // with it and the panel can no longer be shown on the main display.
        if (BottomScreenController.panelOnDefaultDisplay(activity)) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val options = ActivityOptions.makeBasic()
            .setLaunchDisplayId(BottomScreenController.gameDisplayId(activity)).toBundle()
        main.post { EmulatorActivity.closeRunning { activity.startActivity(intent, options) } }
        return null
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                Log.e(TAG, "Library call failed", e)
                main.post { result.error("library_error", e.message, null) }
            }
        }
    }
}
