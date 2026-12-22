package com.sebappz.dsnes

import android.content.Context
import android.content.res.Configuration
import android.hardware.HardwareBuffer
import android.media.Image
import android.util.Log
import android.view.Choreographer
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import io.flutter.embedding.android.FlutterImageView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine

/**
 * The bottom screen's view: the Flutter view alone, or, when a shader is active, the Flutter
 * view rendering into images that the shader module draws on a surface of its own.
 *
 * In the shaded case the Flutter view stays in the layout, fully transparent, so touches
 * still reach it, and a [SurfaceView] under it shows the shaded frames.
 */
class BottomScreenView(private val context: Context) {

    private val shaded = ShaderNative.bottomShaded()
    private val image = if (shaded) FlutterImageView(context, 1, 1, FlutterImageView.SurfaceKind.background) else null

    /* Shaded: the engine draws at 1/PIXEL_SIZE of the screen's pixels, with the density lowered
       by the same factor so the layout keeps its size in dp. Each of its pixels then plays the
       part of a game pixel for the shader, as on the top screen. */
    private var flutter = if (image != null) FlutterView(smallerPixels(context), image) else FlutterView(context)
    private val layer = if (image != null) ShadedLayer(context, image, ::fallBackToPlainView) else null

    private var engine: FlutterEngine? = null
    private var degraded = false

    /** What the host window adds to its layout. */
    val root: View = layer?.let { l ->
        FrameLayout(context).apply {
            addView(l.surface, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            addView(flutter, FrameLayout.LayoutParams(1, 1))
            flutter.alpha = 0f
            flutter.pivotX = 0f
            flutter.pivotY = 0f
            flutter.scaleX = PIXEL_SIZE.toFloat()
            flutter.scaleY = PIXEL_SIZE.toFloat()
            addOnLayoutChangeListener { _, left, top, right, bottom, _, _, _, _ ->
                val w = (right - left) / PIXEL_SIZE
                val h = (bottom - top) / PIXEL_SIZE
                if (!degraded && w > 0 && h > 0 && (flutter.layoutParams.width != w || flutter.layoutParams.height != h)) {
                    flutter.layoutParams = FrameLayout.LayoutParams(w, h)
                    l.resize(w, h)
                }
            }
        }
    } ?: flutter

    /** Whether it has drawn something. */
    val ready: Boolean get() = image != null || flutter.hasRenderedFirstFrame()

    fun putIn(box: ViewGroup, engine: FlutterEngine) {
        box.addView(root, 0, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        attach(engine)
    }

    private fun attach(engine: FlutterEngine) {
        this.engine = engine
        flutter.attachToFlutterEngine(engine)
        // No activity drives this engine's lifecycle: tell it to render.
        engine.lifecycleChannel.appIsResumed()
        if (degraded) return
        layer?.start(engine)
    }

    fun detach() {
        layer?.stop()
        flutter.detachFromFlutterEngine()
        engine = null
    }

    /* The shader module could not take the screen: show the panel the usual way, without the
       effect, instead of leaving the screen blank. */
    private fun fallBackToPlainView() {
        val container = root as? FrameLayout ?: return
        if (degraded) return
        degraded = true
        layer?.stop()
        flutter.detachFromFlutterEngine()
        val plain = FlutterView(context)
        container.removeAllViews()
        container.addView(plain, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        flutter = plain
        engine?.let {
            plain.attachToFlutterEngine(it)
            it.lifecycleChannel.appIsResumed()
        }
    }

    /** Hands each frame the Flutter engine renders to the shader module. */
    private class ShadedLayer(
        context: Context,
        private val image: FlutterImageView,
        private val onRefused: () -> Unit,
    ) : SurfaceHolder.Callback, Choreographer.FrameCallback {
        val surface = SurfaceView(context)
        private var running = false
        private var current: Image? = null
        private var engine: FlutterEngine? = null

        init {
            surface.holder.addCallback(this)
        }

        /** The engine renders at the size of the window, one pixel of the image per pixel of the screen. */
        fun resize(width: Int, height: Int) {
            if (width <= 0 || height <= 0) return
            image.resizeIfNeeded(width, height)
            /* A new size is a new image reader: the engine has to be pointed at its surface. */
            engine?.renderer?.swapSurface(image.surface)
            engine?.renderer?.surfaceChanged(width, height)
        }

        /* An image view only swaps the surface the engine renders to; nothing is rendering yet,
           so the engine is pointed at the image reader here. */
        fun start(engine: FlutterEngine) {
            this.engine = engine
            engine.renderer.startRenderingToSurface(image.surface, false)
            running = true
            Choreographer.getInstance().postFrameCallback(this)
        }

        fun stop() {
            running = false
            engine?.renderer?.stopRenderingToSurface()
            engine = null
            Choreographer.getInstance().removeFrameCallback(this)
            current?.close()
            current = null
        }

        override fun doFrame(frameTimeNanos: Long) {
            if (!running) return
            pull()
            Choreographer.getInstance().postFrameCallback(this)
        }

        private fun pull() {
            val next = try {
                image.imageReader?.acquireLatestImage()
            } catch (e: IllegalStateException) {
                Log.w(TAG, "No free image to read", e)
                null
            } ?: return
            val buffer: HardwareBuffer? = next.hardwareBuffer
            if (buffer != null) {
                ShaderNative.nativeSubmitBottom(buffer)
                buffer.close()
            }
            /* The previous frame stays open until this one has arrived, so the engine cannot
               draw into a buffer the module may still be reading. */
            current?.close()
            current = next
        }

        override fun surfaceCreated(holder: SurfaceHolder) {
            if (!ShaderNative.nativeSetBottomSurface(holder.surface)) {
                Log.w(TAG, "The shader module did not take the bottom screen")
                surface.post(onRefused)
            }
        }

        override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

        override fun surfaceDestroyed(holder: SurfaceHolder) {
            ShaderNative.nativeSetBottomSurface(null)
        }
    }

    private companion object {
        const val TAG = "DSnesBottom"

        /** Screen pixels per engine pixel when shaded. */
        const val PIXEL_SIZE = 2

        const val TEXT_SCALE = 1.2f

        fun smallerPixels(context: Context): Context {
            val config = Configuration(context.resources.configuration)
            config.densityDpi = maxOf(1, config.densityDpi / PIXEL_SIZE)
            /* The panel's small text is hard to read once the shader enlarges it. */
            config.fontScale *= TEXT_SCALE
            return context.createConfigurationContext(config)
        }
    }
}
