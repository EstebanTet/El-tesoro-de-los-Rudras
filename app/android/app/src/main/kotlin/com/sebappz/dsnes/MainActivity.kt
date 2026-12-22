package com.sebappz.dsnes

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Top screen. Bridges Dart's DisplayBridge to [BottomScreenController]. */
class MainActivity : FlutterActivity() {
    companion object {
        private const val REQUEST_NOTIFICATIONS = 4202

        /** What the player left the game for. */
        const val TO_LIBRARY = "library"
        const val TO_SETTINGS = "settings"

        private var current: MainActivity? = null
        private var leftFor: String? = null

        /**
         * The player left the game. When Android has closed this window meanwhile there is
         * nobody to tell: the new one asks with [takeLeftFor], so that it does not just open
         * the game again.
         */
        fun leftGame(place: String) {
            val channel = current?.libraryChannel
            if (channel != null) channel.invokeMethod("leftGame", place) else leftFor = place
        }

        fun takeLeftFor(): String? = leftFor.also { leftFor = null }
    }

    private lateinit var library: LibraryBridge
    private lateinit var shaders: ShaderStore
    private lateinit var backup: DsnesBackup
    private var libraryChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // Two screens: the landscape top screen. One screen (a phone):
        // upright, like any phone app; games choose their own orientation.
        requestedOrientation = if (BottomScreenController.findSecondaryDisplay(this) == null) {
            android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT
        } else {
            android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        }
        super.onCreate(savedInstanceState)
    }

    /** Full screen: the library needs every pixel of the landscape top screen.
     *  Called on every focus gain, because returning from RetroArch or the
     *  emulator brings the bars back. */
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    private fun hideSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        }
    }
    private var gamepads: GamepadBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        library = LibraryBridge(this)
        libraryChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/library")
            .also { it.setMethodCallHandler(library::handle) }
        current = this
        shaders = ShaderStore(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/shaders")
            .setMethodCallHandler(shaders::handle)
        rememberOpenedRom(intent)
        val inputChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/input")
        gamepads?.dispose()
        gamepads = GamepadBridge(applicationContext, inputChannel).also {
            inputChannel.setMethodCallHandler(it::handle)
        }
        backup = DsnesBackup(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/backup")
            .setMethodCallHandler(backup::handle)
        val secrets = SecretStore(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/secrets")
            .setMethodCallHandler(secrets::handle)
        val ra = RaChannel.of(applicationContext)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RaChannel.NAME)
            .setMethodCallHandler(ra::handle)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.sebappz.dsnes/display")
        BottomScreenController.mainChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDisplays" -> result.success(BottomScreenController.describeDisplays(this))
                "isBottomShowing" -> result.success(BottomScreenController.isShowing)
                "setPanelDisplay" -> {
                    BottomScreenController.panelDisplayId =
                        call.argument<Int>("id") ?: BottomScreenController.AUTO_DISPLAY
                    result.success(null)
                }
                "appVersion" -> result.success(
                    packageManager.getPackageInfo(packageName, 0).versionName,
                )
                "canInstallApks" -> result.success(ApkInstaller.canInstall(this))
                "openInstallPermission" -> {
                    ApkInstaller.openPermission(this)
                    result.success(null)
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("args", "path missing", null)
                    } else {
                        ApkInstaller.install(this, path) { error ->
                            if (error == null) result.success(null) else result.error("install", error, null)
                        }
                    }
                }
                "canDrawOverlays" -> result.success(Settings.canDrawOverlays(this))
                "requestOverlayPermission" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName"),
                        ),
                    )
                    result.success(null)
                }
                "showBottom" -> {
                    call.argument<String>("config")?.let { BottomScreenController.lastConfig = it }
                    val error = if (call.argument<String>("mode") == "activity") {
                        BottomScreenController.show(this, overlay = false)
                    } else if (!Settings.canDrawOverlays(this)) {
                        "overlay_permission_needed"
                    } else if (BottomScreenController.findBottomDisplay(this) == null) {
                        "no_secondary_display"
                    } else {
                        requestNotificationPermission()
                        BottomScreenService.start(
                            this,
                            call.argument<String>("notificationTitle") ?: "",
                            call.argument<String>("notificationText") ?: "",
                            call.argument<String>("notificationHide") ?: "",
                        )
                        null
                    }
                    if (error == null) result.success(null) else result.error(error, null, null)
                }
                "hideBottom" -> {
                    BottomScreenService.stop(this)
                    BottomScreenController.hide()
                    result.success(null)
                }
                "sendConfig" -> {
                    call.argument<String>("config")?.let { BottomScreenController.sendConfig(it) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Android 13+ hides the service notification (and its Hide button)
     * until the user allows notifications; the service runs either way.
     * Android stops asking after the user declines twice.
     */
    private fun requestNotificationPermission() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) return
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS &&
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        ) {
            BottomScreenService.repostNotification(this)
        }
    }

    /** A ROM another app opened with VIEW: kept for Dart, which is told when it is already running. */
    private fun rememberOpenedRom(intent: Intent?): Boolean {
        val uri = intent?.takeIf { it.action == Intent.ACTION_VIEW }?.data ?: return false
        library.openRom(uri)
        return true
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (rememberOpenedRom(intent)) libraryChannel?.invokeMethod("romOpened", null)
    }

    @Deprecated("Activity result API is not used to keep FlutterActivity as is")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == LibraryBridge.REQUEST_PICK_FOLDER) {
            library.onPickResult(resultCode, data)
            return
        }
        if (requestCode == LibraryBridge.REQUEST_PICK_IMAGE) {
            library.onImageResult(resultCode, data)
            return
        }
        if (::shaders.isInitialized && shaders.onActivityResult(requestCode, resultCode, data)) return
        if (::backup.isInitialized && backup.onActivityResult(requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        if (current === this) current = null
        gamepads?.dispose()
        gamepads = null
        BottomScreenController.hideIfHostedBy(this)
        super.onDestroy()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        BottomScreenController.mainChannel = null
        libraryChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
