package com.sebappz.dsnes

/**
 * Shaders for the built-in emulator's two screens (RetroArch Slang presets, run by
 * librashader). The code is in `cpp/shaders/`; this is its only Kotlin entry point.
 *
 * A preset applies to the next game window: set it before the emulator's surface is
 * created. An empty path means no shader, which is the default.
 */
object ShaderNative {
    init {
        System.loadLibrary("dsnes_emu")
    }

    /** False when the app was built without shaders or librashader is missing. */
    @JvmStatic external fun nativeAvailable(): Boolean

    @JvmStatic external fun nativeSetPreset(path: String)

    /** The shaded bottom screen's surface; null releases it. True when the module draws on it. */
    @JvmStatic external fun nativeSetBottomSurface(surface: android.view.Surface?): Boolean

    /** One frame rendered by the bottom Flutter engine. The module keeps its own reference. */
    @JvmStatic external fun nativeSubmitBottom(buffer: android.hardware.HardwareBuffer)

    @Volatile
    private var presetActive = false

    /**
     * Whether the bottom (companion) screen is shaded too. The user chooses it; it is on by
     * default, so with a shader active both screens have it.
     */
    @Volatile
    var bottomEnabled = true

    fun setPreset(path: String?) {
        presetActive = !path.isNullOrEmpty()
        nativeSetPreset(path ?: "")
    }

    /** True when the bottom screen should be drawn through the shader. */
    fun bottomShaded(): Boolean =
        presetActive && bottomEnabled &&
            android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q &&
            nativeAvailable()
}
