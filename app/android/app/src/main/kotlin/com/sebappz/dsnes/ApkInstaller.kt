package com.sebappz.dsnes

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import java.io.File

/**
 * Installs a downloaded DSnes update through the system PackageInstaller.
 * Android always asks the user to confirm; [InstallResultReceiver] opens that
 * screen. The APK must be signed with the same key as the installed app, or
 * the system refuses it.
 */
object ApkInstaller {
    private const val TAG = "DSnesUpdate"

    fun canInstall(context: Context): Boolean = context.packageManager.canRequestPackageInstalls()

    fun openPermission(activity: Activity) {
        activity.startActivity(
            Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${activity.packageName}"),
            ),
        )
    }

    /** Copies [path] into an install session off the main thread, then commits it. */
    fun install(activity: Activity, path: String, done: (String?) -> Unit) {
        val app = activity.applicationContext
        val main = Handler(Looper.getMainLooper())
        Thread {
            val error = try {
                val file = File(path)
                val installer = app.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                params.setAppPackageName(app.packageName)
                val id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    file.inputStream().use { input ->
                        session.openWrite("dsnes.apk", 0, file.length()).use { output ->
                            input.copyTo(output)
                            session.fsync(output)
                        }
                    }
                    var flags = PendingIntent.FLAG_UPDATE_CURRENT
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) flags = flags or PendingIntent.FLAG_MUTABLE
                    val status = PendingIntent.getBroadcast(
                        app, id, Intent(app, InstallResultReceiver::class.java), flags,
                    )
                    session.commit(status.intentSender)
                }
                null
            } catch (e: Exception) {
                Log.w(TAG, "install failed", e)
                e.message ?: "install failed"
            }
            main.post { done(error) }
        }.start()
    }
}

/** Shows the system's confirm screen and logs how the install ended. */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                val confirm = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                } else {
                    intent.getParcelableExtra(Intent.EXTRA_INTENT)
                }
                confirm?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                confirm?.let(context::startActivity)
            }
            PackageInstaller.STATUS_SUCCESS -> Log.i("DSnesUpdate", "installed")
            else -> Log.w(
                "DSnesUpdate",
                "install ended with $status: ${intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)}",
            )
        }
    }
}
