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
import java.io.File
import java.util.concurrent.Executors

/**
 * Where the shader presets live: the ones bundled in the APK (assets/shaders/, copied to
 * the app's storage because librashader reads files) and the ones the user imports.
 *
 * A preset is chosen by id: `bundled/<name>` or `imported/<folder>/<path of the .slangp>`.
 * Only Slang presets (.slangp) are accepted; RetroArch's older GLSL presets (.glslp) are not.
 */
class ShaderStore(private val activity: Activity) {

    companion object {
        const val REQUEST_IMPORT = 4220
        private const val TAG = "DSnesShaders"
        private const val ROOT = "shaders"
        private const val BUNDLED = "bundled"
        private const val IMPORTED = "imported"
        private const val MAX_FILES = 2000
        private const val MAX_BYTES = 64L * 1024 * 1024
        private const val MAX_DEPTH = 10
        private const val MAX_PRESETS = 300

        /** Bundled presets: id, name, path inside assets/shaders. The list is shown sorted by name. */
        private val BUNDLED_PRESETS = listOf(
            Triple("sharp-bilinear", "Sharp bilinear", "pixel-art-scaling/sharp-bilinear.slangp"),
            Triple("zfast-lcd", "zfast LCD", "handheld/zfast-lcd.slangp"),
            Triple("crt-easymode", "CRT easymode", "crt/crt-easymode.slangp"),
            Triple("zfast-crt", "zfast CRT", "crt/zfast-crt.slangp"),
            Triple("4xbrz", "4xBRZ", "edge-smoothing/xbrz/4xbrz-linear.slangp"),
            Triple("pixel-aa", "Pixel AA", "pixel-art-scaling/pixel_aa.slangp"),
            Triple("scalefx", "ScaleFX", "edge-smoothing/scalefx/scalefx.slangp"),
            Triple("smaa-bicubic", "SMAA + bicubic", "anti-aliasing/smaa-bicubic-sharp.slangp"),
            Triple("dot", "Dot", "handheld/dot.slangp"),
            Triple("authentic-gbc", "Authentic GBC", "handheld/authentic_gbc_fast.slangp"),
            Triple("crt-beans", "CRT beans", "crt/crt-beans-fast.slangp"),
            Triple("crt-nobody", "CRT nobody", "crt/crt-nobody.slangp"),
            Triple("rudra-light", "Luz y contornos", "rudra/luz.slangp"),
        )

        /** A picture mode for the pause menu: preset id (null = no shader), group and name. */
        class Mode(val id: String?, val group: String, val name: String)

        /** The bundled presets by kind, plus the one the user imported, if any. */
        fun modes(context: Context): List<Mode> {
            val groups = listOf(
                "light" to listOf("rudra-light"),
                "pixel" to listOf("sharp-bilinear", "pixel-aa"),
                "crt" to listOf("zfast-crt", "crt-easymode", "crt-beans", "crt-nobody"),
                "smooth" to listOf("scalefx", "4xbrz", "smaa-bicubic"),
                "lcd" to listOf("zfast-lcd", "dot", "authentic-gbc"),
            )
            val names = BUNDLED_PRESETS.associate { it.first to it.second }
            val bundled = groups.flatMap { (group, ids) -> ids.map { Mode("$BUNDLED/$it", group, names.getValue(it)) } }
            val custom = customId(context)?.let { Mode(it, "own", File(it).nameWithoutExtension) }
            return listOf(Mode(null, "none", "")) + bundled + listOfNotNull(custom)
        }

        private fun marker(context: Context) = File(File(context.filesDir, ROOT), "custom")

        private fun customId(context: Context): String? =
            marker(context).takeIf { it.isFile }?.readText()?.trim()?.takeIf { resolve(context, it) != null }

        /** Absolute path of the preset [id], or null when it is empty or gone. */
        fun resolve(context: Context, id: String?): String? {
            if (id.isNullOrBlank() || id.contains("..")) return null
            val root = File(context.filesDir, ROOT)
            val file = if (id.startsWith("$BUNDLED/")) {
                val preset = BUNDLED_PRESETS.firstOrNull { "$BUNDLED/${it.first}" == id } ?: return null
                try {
                    extractBundled(context)
                } catch (e: Exception) {
                    /* An effect that cannot be prepared must not keep the game from starting. */
                    Log.w(TAG, "Could not prepare the bundled shaders", e)
                    return null
                }
                File(File(root, BUNDLED), preset.third)
            } else if (id.startsWith("$IMPORTED/")) {
                File(root, id)
            } else {
                return null
            }
            return file.takeIf { it.isFile }?.absolutePath
        }

        private fun extractBundled(context: Context) {
            val dir = File(File(context.filesDir, ROOT), BUNDLED)
            val stamp = File(dir, ".version")
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            val version = "${info.longVersionCode}-${info.lastUpdateTime}"
            if (stamp.isFile && stamp.readText() == version) return
            dir.deleteRecursively()
            copyAsset(context, ROOT, dir)
            stamp.writeText(version)
        }

        private fun copyAsset(context: Context, path: String, dest: File) {
            val children = context.assets.list(path) ?: emptyArray()
            if (children.isEmpty()) {
                dest.parentFile?.mkdirs()
                context.assets.open(path).use { input -> dest.outputStream().use { input.copyTo(it) } }
                return
            }
            dest.mkdirs()
            for (name in children) copyAsset(context, "$path/$name", File(dest, name))
        }
    }

    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingImport: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "list" -> background(result) { list() }
            "import" -> pickFolder(result)
            "setCustom" -> {
                val id = call.argument<String>("id") ?: return result.error("bad_args", null, null)
                background(result) { setCustom(id) }
            }
            "cancelImport" -> background(result) { pendingDir().deleteRecursively() }
            else -> result.notImplemented()
        }
    }

    private fun list(): Map<String, Any?> {
        val items = BUNDLED_PRESETS.map {
            mapOf("id" to "$BUNDLED/${it.first}", "name" to it.second, "bundled" to true, "folder" to null)
        }.toMutableList()
        /* Only the last preset loaded from a file is kept in the list. */
        val custom = customId()
        if (custom != null) {
            items.add(
                mapOf(
                    "id" to custom,
                    "name" to custom.removePrefix("$IMPORTED/").removeSuffix(".slangp"),
                    "bundled" to false,
                    "folder" to null,
                ),
            )
        }
        return mapOf("available" to ShaderNative.nativeAvailable(), "items" to items)
    }

    private fun presetsIn(folder: File): List<File> =
        folder.walkTopDown().filter { it.isFile && it.extension.equals("slangp", true) }
            .take(MAX_PRESETS).sortedBy { it.path }.toList()

    private fun marker() = marker(activity)

    private fun customId(): String? = customId(activity)

    private fun pendingDir() = File(File(activity.filesDir, ROOT), "pending")

    /**
     * Makes [id] the preset kept in the list. The folder just picked waits in `pending` until
     * then, so cancelling the choice leaves the previous import as it was.
     */
    private fun setCustom(id: String): Boolean {
        if (!id.startsWith("$IMPORTED/") || id.contains("..")) return false
        val folder = id.split('/').getOrNull(1) ?: return false
        val waiting = File(pendingDir(), folder)
        if (waiting.isDirectory) {
            val relative = id.substringAfter("$IMPORTED/$folder/", "")
            if (!File(waiting, relative).isFile) return false
            val imported = File(File(activity.filesDir, ROOT), IMPORTED)
            imported.listFiles()?.forEach { it.deleteRecursively() }
            imported.mkdirs()
            if (!waiting.renameTo(File(imported, folder))) return false
            pendingDir().deleteRecursively()
        }
        if (resolve(activity, id) == null) return false
        marker().writeText(id)
        return true
    }

    private fun presetIds(folder: File): List<String> =
        presetsIn(folder).map { "$IMPORTED/${folder.name}/${it.relativeTo(folder).path}" }

    private fun pickFolder(result: MethodChannel.Result) {
        pendingImport?.success(null)
        pendingImport = result
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivityForResult(i, REQUEST_IMPORT)
    }

    /** From MainActivity.onActivityResult; true when the request was ours. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_IMPORT) return false
        val r = pendingImport ?: return true
        pendingImport = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            r.success(null)
            return true
        }
        background(r) { import(uri) }
        return true
    }

    /** Copies the picked folder as it is (a preset points to its shaders by relative path). */
    private fun import(tree: Uri): Map<String, Any?> {
        val docId = DocumentsContract.getTreeDocumentId(tree)
        val name = docId.substringAfterLast(':').substringAfterLast('/')
            .replace(Regex("[^A-Za-z0-9._ -]"), "_").ifBlank { "shaders" }
        val pending = pendingDir()
        pending.deleteRecursively()
        val tmp = File(pending, name)
        return try {
            val budget = Budget()
            copyTree(tree, docId, tmp, 0, budget)
            val presets = presetsIn(tmp)
            when {
                presets.isEmpty() -> {
                    val glsl = tmp.walkTopDown().any { it.isFile && it.extension.equals("glslp", true) }
                    pending.deleteRecursively()
                    mapOf("error" to if (glsl) "shader_import_glslp" else "shader_import_none")
                }
                else -> {
                    val ids = presetIds(tmp)
                    if (ids.size == 1) setCustom(ids[0])
                    mapOf("presets" to ids)
                }
            }
        } catch (e: TooBig) {
            pending.deleteRecursively()
            mapOf("error" to "shader_import_big")
        } catch (e: Exception) {
            Log.w(TAG, "Could not import $tree", e)
            pending.deleteRecursively()
            mapOf("error" to "shader_import_failed")
        }
    }

    private class Budget(var files: Int = 0, var bytes: Long = 0)

    private class TooBig : RuntimeException()

    private fun copyTree(tree: Uri, parentId: String, into: File, depth: Int, budget: Budget) {
        if (depth > MAX_DEPTH) throw TooBig()
        into.mkdirs()
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId)
        val columns = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
        )
        activity.contentResolver.query(children, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0)
                val name = c.getString(1).replace('/', '_')
                if (name.startsWith(".") || name == "..") continue
                if (c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR) {
                    copyTree(tree, id, File(into, name), depth + 1, budget)
                    continue
                }
                if (++budget.files > MAX_FILES) throw TooBig()
                val doc = DocumentsContract.buildDocumentUriUsingTree(tree, id)
                File(into, name).outputStream().use { out ->
                    activity.contentResolver.openInputStream(doc)?.use { input ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = input.read(buf)
                            if (n < 0) break
                            budget.bytes += n
                            if (budget.bytes > MAX_BYTES) throw TooBig()
                            out.write(buf, 0, n)
                        }
                    }
                }
            }
        }
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                Log.w(TAG, "Shader store call failed", e)
                main.post { result.error("shader_failed", e.message, null) }
            }
        }
    }
}
