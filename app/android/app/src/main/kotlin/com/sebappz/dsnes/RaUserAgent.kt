package com.sebappz.dsnes

import android.content.Context
import android.os.Build

/**
 * The User-Agent of every request to RetroAchievements. The server tells emulators apart by it:
 * without one it records the game as played on an "Unknown Emulator". It carries only the app's
 * name and version, the Android version and the rcheevos clause, never the package suffix, the
 * device model or anything about the user.
 */
object RaUserAgent {
    private const val NAME = "TesoroDeLosRudras"

    @Volatile var value: String = NAME
        private set

    fun init(context: Context) {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName
        value = compose(version, Build.VERSION.RELEASE, RaNative.nativeUserAgentClause())
    }

    /* Shape: "TesoroDeLosRudras/0.12.0 (Android 13) rcheevos/12.4.0"; a part that is unknown is left out. */
    fun compose(version: String?, androidVersion: String?, clause: String): String =
        listOfNotNull(
            version?.let { "$NAME/${clean(it)}" } ?: NAME,
            androidVersion?.let { clean(it) }?.ifEmpty { null }?.let { "(Android $it)" },
            clean(clause).ifEmpty { null },
        ).joinToString(" ")

    /* A header value cannot hold a line break, and these strings come from the build and the system. */
    private fun clean(text: String): String = text.filter { it.code in 0x20..0x7e }.trim()
}
