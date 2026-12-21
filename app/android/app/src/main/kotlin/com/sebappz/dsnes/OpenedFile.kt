package com.sebappz.dsnes

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log

/** Looks at a file by its URI: its name, and whether it is a SNES ROM. */
object OpenedFile {
    private const val TAG = "DSnesOpenedFile"

    fun displayName(context: Context, uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        return context.contentResolver
            .query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getString(0) else null }
            ?: uri.lastPathSegment
    }

    /** Name of the ROM inside a zip; null when there is none or the zip can't be read. */
    fun zipRomName(context: Context, uri: Uri): String? = try {
        context.contentResolver.openInputStream(uri)?.use(RomFile::nameInZip)
    } catch (e: Exception) {
        Log.w(TAG, "Could not read zip $uri", e)
        null
    }

    /** Reads the file when it is a zip: not for the main thread. */
    fun isRom(context: Context, uri: Uri): Boolean = try {
        val name = displayName(context, uri)
        name != null && RomFile.isSupportedName(name) &&
            (RomFile.extension(name) != "zip" || zipRomName(context, uri) != null)
    } catch (e: Exception) {
        Log.w(TAG, "Could not read $uri", e)
        false
    }
}
