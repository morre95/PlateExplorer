package com.plateexplorer.plate_explorer

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.view.View
import androidx.camera.core.CameraSelector
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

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
                pending != null -> result.error("busy", "Väntar på kamerabehörighet", null)
                else -> {
                    pending = result
                    requestPermissions(arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA)
                }
            }
        }
        flutterEngine.platformViewsController.registry.registerViewFactory(
            CAMERA, object : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
                override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
                    Scanner(context, this@MainActivity, channel, viewId)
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

// CameraX owns the preview and buffers. ML Kit performs recognition asynchronously.
// Keeping the proxy open until completion limits us to one in-flight frame.
private class Scanner(
    context: Context,
    owner: MainActivity,
    private val channel: MethodChannel,
    private val id: Int
) : PlatformView {
    private val view = PreviewView(context).apply {
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
        scaleType = PreviewView.ScaleType.FIT_CENTER
    }
    private val preview = Preview.Builder().build()
    private val analysis = ImageAnalysis.Builder()
        .setTargetResolution(android.util.Size(1280, 720))
        .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
        .build()
    private val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    private var provider: ProcessCameraProvider? = null
    private var disposed = false
    private var lastTime = -150L

    init {
        val main = ContextCompat.getMainExecutor(context)
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (!disposed) {
                try {
                    val camera = future.get()
                    provider = camera
                    preview.setSurfaceProvider(view.surfaceProvider)
                    analysis.setAnalyzer(main) { image -> read(image) }
                    camera.bindToLifecycle(owner, CameraSelector.DEFAULT_BACK_CAMERA, preview, analysis)
                } catch (_: Exception) {
                    reportError("Kunde inte starta den bakre kameran.")
                }
            }
        }, main)
    }

    private fun reportError(message: String) {
        if (!disposed) channel.invokeMethod("failure", mapOf("id" to id, "message" to message))
    }

    @androidx.annotation.OptIn(ExperimentalGetImage::class)
    private fun read(proxy: ImageProxy) {
        val now = android.os.SystemClock.elapsedRealtime()
        val media = proxy.image
        if (disposed || media == null || now - lastTime < 120) {
            proxy.close()
            return
        }
        lastTime = now
        try {
            val input = InputImage.fromMediaImage(media, proxy.imageInfo.rotationDegrees)
            recognizer.process(input).addOnCompleteListener { task ->
                try {
                    if (!disposed && task.isSuccessful) {
                        val lines = task.result.textBlocks.flatMap { it.lines }.map { it.text }
                        channel.invokeMethod("frame", mapOf("id" to id, "lines" to lines, "ms" to now))
                    } else if (!disposed) {
                        reportError("Textigenkänningen misslyckades.")
                    }
                } finally {
                    proxy.close()
                }
            }
        } catch (_: Exception) {
            proxy.close()
            reportError("Kunde inte analysera kamerabilden.")
        }
    }

    override fun getView(): View = view

    override fun dispose() {
        disposed = true
        analysis.clearAnalyzer()
        provider?.unbind(preview, analysis)
        recognizer.close()
    }
}
