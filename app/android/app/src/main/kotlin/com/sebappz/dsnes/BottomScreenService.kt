package com.sebappz.dsnes

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Foreground service that keeps the bottom screen up while RetroArch is the
 * app in front (service mode). The Presentation uses this service as its
 * context with an overlay window type.
 */
class BottomScreenService : Service() {

    companion object {
        private const val CHANNEL_ID = "bottom_screen"
        private const val NOTIFICATION_ID = 1
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        const val EXTRA_HIDE = "hide"
        private const val ACTION_HIDE = "com.sebappz.dsnes.HIDE_BOTTOM"

        private var lastTexts = Triple("", "", "")

        fun start(context: Context, title: String, text: String, hide: String) {
            lastTexts = Triple(title, text, hide)
            val i = Intent(context, BottomScreenService::class.java)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_TEXT, text)
                .putExtra(EXTRA_HIDE, hide)
            context.startForegroundService(i)
        }

        /**
         * Posts the notification again once the user allows notifications:
         * the one posted before that was dropped by Android.
         */
        fun repostNotification(context: Context) {
            if (!BottomScreenController.isShowing) return
            val (title, text, hide) = lastTexts
            start(context, title, text, hide)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, BottomScreenService::class.java))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HIDE) {
            // "Hide" button in the notification.
            stopSelf()
            return START_NOT_STICKY
        }
        // Texts come translated from Dart (see DisplayBridge.show).
        val title = intent?.getStringExtra(EXTRA_TITLE) ?: ""
        val text = intent?.getStringExtra(EXTRA_TEXT) ?: ""
        val hide = intent?.getStringExtra(EXTRA_HIDE) ?: ""
        val notification = buildNotification(title, text, hide)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        if (BottomScreenController.show(this, overlay = true) != null) {
            stopSelf()
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        BottomScreenController.hide()
        super.onDestroy()
    }

    private fun buildNotification(title: String, text: String, hide: String): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, title, NotificationManager.IMPORTANCE_LOW),
            )
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = Notification.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(open)
            .setOngoing(true)
        if (hide.isNotEmpty()) {
            val stop = PendingIntent.getService(
                this, 1,
                Intent(this, BottomScreenService::class.java).setAction(ACTION_HIDE),
                PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(Notification.Action.Builder(null, hide, stop).build())
        }
        return builder.build()
    }
}
