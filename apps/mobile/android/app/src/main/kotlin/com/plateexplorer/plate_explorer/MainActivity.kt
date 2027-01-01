package com.plateexplorer.plate_explorer

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.hardware.display.DisplayManager
import android.os.SystemClock
import android.util.Size
import android.view.View
import android.widget.FrameLayout
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.util.concurrent.Executors

private const val CAMERA = "plate_explorer/camera"
private const val REQUEST_CAMERA = 421

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CAMERA)
        channel.setMethodCallHandler { call, result ->
            when {
                call.method != "requestCamera" -> result.notImplemented()
                checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED ->
                    result.success(true)
                pending != null -> result.error("busy", null, null)
                else -> {
                    pending = result
                    requestPermissions(arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA)
                }
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            CAMERA, object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
                    Scanner(context, this@MainActivity, channel, viewId, args as? String)
            }
        )
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == REQUEST_CAMERA) {
            pending?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pending = null
        }
    }
}

private class Scanner(
    context: Context,
    owner: MainActivity,
    private val channel: MethodChannel,
    private val id: Int,
    private val engine: String?
) : PlatformView, DisplayManager.DisplayListener {
    private val cameraView = PreviewView(context).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FIT_CENTER
    }
    private val plateOverlay = PlateOverlay(context)
    private val view = FrameLayout(context).apply {
        addView(cameraView)
        addView(plateOverlay)
    }
    private val displays = context.getSystemService(DisplayManager::class.java)
    private val main = ContextCompat.getMainExecutor(context)
    private val worker = Executors.newSingleThreadExecutor()
    private val resolution = ResolutionSelector.Builder()
        .setAspectRatioStrategy(AspectRatioStrategy.RATIO_16_9_FALLBACK_AUTO_STRATEGY)
        .setResolutionStrategy(ResolutionStrategy(
            Size(1280, 720), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER
        ))
        .build()
    private val preview = Preview.Builder().setResolutionSelector(resolution).build()
    private val analysis = ImageAnalysis.Builder()
        .setResolutionSelector(resolution)
        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
        .build()
    private var scanner: PlateScanner? = null
    private var provider: ProcessCameraProvider? = null
    @Volatile private var disposed = false
    private var lastTime = -150L

    init {
        displays.registerDisplayListener(this, null)
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (!disposed) {
                try {
                    val camera = future.get()
                    provider = camera
                    preview.setSurfaceProvider(cameraView.surfaceProvider)
                    analysis.setAnalyzer(worker, ::read)
                    camera.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
                } catch (_: Exception) {
                    reportError("camera")
                }
            }
        }, main)
    }

    override fun onDisplayChanged(displayId: Int) {
        val display = view.display ?: return
        if (display.displayId == displayId) analysis.targetRotation = display.rotation
    }

    override fun onDisplayAdded(displayId: Int) = Unit
    override fun onDisplayRemoved(displayId: Int) = Unit

    private fun reportError(code: String) {
        if (!disposed) channel.invokeMethod("failure", mapOf("id" to id, "code" to code))
    }

    private fun read(proxy: ImageProxy) {
        try {
            val now = SystemClock.elapsedRealtime()
            if (disposed || now - lastTime < 120) return
            lastTime = now
            val reader = scanner ?: PlateScanner.create(view.context.assets, engine).also { scanner = it }
            if (disposed) return
            val toSensor = Matrix()
            val invertible = proxy.imageInfo.sensorToBufferTransformMatrix.invert(toSensor)
            val frame = proxy.toBitmap()
            val plates = try {
                reader.scan(frame, proxy.imageInfo.rotationDegrees)
            } finally {
                frame.recycle()
            }
            val lines = plates.mapNotNull { it.text }
            val observations = plates.map { plate ->
                val box = plate.bounds
                mapOf(
                    "text" to plate.candidate, "scores" to plate.scores,
                    "box" to listOf(box.left, box.top, box.width(), box.height())
                )
            }
            val rejection = if (plates.all { it.rejection != null }) plates.firstOrNull()?.rejection else null
            main.execute {
                if (disposed) return@execute
                val toView = cameraView.sensorToViewTransform
                plateOverlay.outlines = if (invertible && toView != null) {
                    toSensor.postConcat(toView)
                    plates.map { plate ->
                        val path = Path()
                        val points = plate.corners
                        if (points == null) {
                            path.addRect(plate.bounds, Path.Direction.CW)
                        } else {
                            path.moveTo(points[0], points[1])
                            for (i in 2..6 step 2) path.lineTo(points[i], points[i + 1])
                            path.close()
                        }
                        path.transform(toSensor)
                        path to (plate.rejection != null)
                    }
                } else emptyList()
                // Empty frames are significant: they break a streak in PlateReader.
                channel.invokeMethod("frame", mapOf(
                    "id" to id, "lines" to lines, "ms" to now, "detected" to plates.isNotEmpty(),
                    "observations" to observations, "rejection" to rejection
                ))
            }
        } catch (_: Exception) {
            val code = if (scanner == null) "engine" else "analysis"
            main.execute { reportError(code) }
        } finally {
            proxy.close()
        }
    }

    override fun getView(): View = view

    override fun dispose() {
        disposed = true
        displays.unregisterDisplayListener(this)
        analysis.clearAnalyzer()
        provider?.unbind(preview, analysis)
        // Let any in-flight recognition finish before closing its models.
        worker.execute { scanner?.close() }
        worker.shutdown()
    }
}

private class PlateOverlay(context: Context) : View(context) {
    private val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 2 * resources.displayMetrics.density
    }
    var outlines = emptyList<Pair<Path, Boolean>>()
        set(value) {
            field = value
            invalidate()
        }

    override fun onDraw(canvas: Canvas) {
        for ((path, rejected) in outlines) {
            stroke.color = if (rejected) Color.rgb(255, 190, 90) else Color.rgb(100, 229, 189)
            canvas.drawPath(path, stroke)
        }
    }
}
