package com.sebappz.dsnes

import android.app.Activity
import android.app.ActivityOptions
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

/**
 * Finds the player's ROM of the game: picks a folder (Storage Access Framework),
 * looks at the ROMs in it and starts the emulator with the one of this game.
 */
class LibraryBridge(private val activity: Activity) {

    companion object {
        const val REQUEST_PICK_FOLDER = 4201
        private const val TAG = "DSnesLibrary"
        private val ROM_EXTENSIONS = RomFile.EXTENSIONS
        private val ROM_IN_ZIP = RomFile.IN_ZIP
        private const val MAX_DEPTH = 3
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingPick: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pickFolder" -> pickFolder(result)
            "scanFolder" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                background(result) { scan(Uri.parse(uri)) }
            }
            "ownGame" -> background(result) { OwnGame.describe(activity) }
            "hashRom" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                val zip = call.argument<Boolean>("zip") ?: false
                background(result) { hashRom(Uri.parse(uri), zip) }
            }
            "gameLanguage" -> result.success(RudraVersions(activity).playing)
            "chooseLanguage" -> {
                RudraRom.Language.entries.firstOrNull { it.code == call.argument<String>("code") }
                    ?.let { language ->
                        RudraVersions(activity).apply {
                            remember(language)
                            playing = language.code
                        }
                    }
                result.success(null)
            }
            "takeLeftFor" -> result.success(MainActivity.takeLeftFor())
            "playInternal" -> {
                val uri = call.argument<String>("uri") ?: return result.error("bad_args", null, null)
                val zip = call.argument<Boolean>("zip") ?: false
                val extras = Intent()
                    .putExtra(EmulatorActivity.EXTRA_ERROR_TEXT, call.argument<String>("errorText") ?: "")
                    .putExtra(EmulatorActivity.EXTRA_CONFIG, call.argument<String>("config"))
                    .putExtra(EmulatorActivity.EXTRA_SHOW_BOTTOM, call.argument<Boolean>("showBottom") ?: false)
                    .putExtra(EmulatorActivity.EXTRA_PHONE_LAYOUT, call.argument<String>("phoneLayout"))
                    .putExtra(EmulatorActivity.EXTRA_INLINE_PANEL, call.argument<Boolean>("inlinePanel") ?: false)
                    .putExtra(EmulatorActivity.EXTRA_FF_VOLUME, call.argument<Int>("fastForwardVolume") ?: 100)
                    .putExtra(EmulatorActivity.EXTRA_SHADER_BOTTOM, call.argument<Boolean>("shaderBottom") ?: true)
                    .putExtra(EmulatorActivity.EXTRA_TEXTS, android.os.Bundle().apply {
                        call.argument<Map<String, String>>("texts")?.forEach { (k, v) -> putString(k, v) }
                        // Those of each language of the game, when the menus follow it.
                        call.argument<Map<String, Map<String, String>>>("textsFor")?.forEach { (language, texts) ->
                            putBundle(language, android.os.Bundle().apply { texts.forEach { (k, v) -> putString(k, v) } })
                        }
                    })
                    .putExtra(EmulatorActivity.EXTRA_KEYS, android.os.Bundle().apply {
                        call.argument<Map<String, Int>>("keys")?.forEach { (k, v) -> putInt(k, v) }
                    })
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
        r.success(mapOf("uri" to uri.toString(), "label" to docId.substringAfter(':')))
    }

    // ---- scan ----

    private fun scan(tree: Uri): List<Map<String, Any?>> {
        val roms = mutableListOf<Map<String, Any?>>()
        var cover: Pair<Int, Uri>? = null
        val images = mutableListOf<Uri>()
        walk(tree, DocumentsContract.getTreeDocumentId(tree), 0) { docId, name, size ->
            val uri = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
            if (RudraVersions.isPatchName(name) && size in 1..RudraVersions.MAX_PATCH_BYTES) keepRudraPatch(name, uri)
            CoverArt.rank(name)?.takeIf { size in 1..CoverArt.MAX_BYTES && it < (cover?.first ?: 99) }?.let { cover = it to uri }
            if (CoverArt.isImage(name) && size in 1..CoverArt.MAX_BYTES) images += uri
            if (!RomFile.isSupportedName(name)) return@walk
            val zip = RomFile.extension(name) == "zip"
            val rom = look(uri, zip)
            if (zip && rom == null && size in 1..RudraVersions.MAX_PATCH_BYTES) keepZippedPatches(name, uri)
            roms += mapOf(
                "name" to name,
                "ext" to RomFile.extension(name),
                "uri" to uri.toString(),
                "size" to size,
                "innerName" to rom?.name,
                "isGame" to (RudraRom.isRudraName(name) && (!zip || rom != null) || rom?.isRudra == true),
            )
        }
        // Whatever its name, when it is the only image there.
        keepCover(cover?.second ?: images.singleOrNull())
        return roms
    }

    private fun keepCover(uri: Uri?) {
        val art = CoverArt(activity)
        try {
            if (uri == null) { if (!OwnGame.keepCover(activity)) art.forget() } else activity.contentResolver.openInputStream(uri)?.use(art::keep)
        } catch (e: Exception) {
            Log.w(TAG, "Could not read the cover", e)
        }
    }

    /** What the ROM at [uri] is; null when it can't be read or the zip has none. */
    private fun look(uri: Uri, zip: Boolean): RomFile.Look? = try {
        activity.contentResolver.openInputStream(uri)?.use { if (zip) RomFile.lookInZip(it) else RomFile.look(null, it) }
    } catch (e: Exception) {
        Log.w(TAG, "Could not read $uri", e)
        null
    }

    /** Translations of Rudra no Hihou in the ROM folder, for the language choice. */
    private fun keepRudraPatch(name: String, uri: Uri) {
        try {
            activity.contentResolver.openInputStream(uri)?.use { RudraVersions(activity).keepPatch(name, it.readBytes()) }
        } catch (e: Exception) {
            Log.w(TAG, "Could not read patch $name", e)
        }
    }

    private fun keepZippedPatches(zip: String, uri: Uri) {
        try {
            val found = activity.contentResolver.openInputStream(uri)?.use { RudraVersions.patchesInZip(it) }.orEmpty()
            found.forEach { (name, bytes) -> RudraVersions(activity).keepPatch("${zip}_$name", bytes) }
        } catch (e: Exception) {
            Log.w(TAG, "Could not read the patches in $zip", e)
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

    // ---- emulator ----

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
                    uri.lastPathSegment.orEmpty()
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
        // in its own task (see its taskAffinity), or Android moves the app there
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
