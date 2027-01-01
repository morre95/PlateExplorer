package com.plateexplorer.plate_explorer

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import ai.onnxruntime.OnnxJavaType
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer

// Bounds are in the original (unrotated) CameraX buffer, even for portrait previews.
internal data class Plate(val bounds: RectF, val text: String?)

// A camera session owns exactly one scanner. Construction, inference and
// cleanup all run on the analysis worker, including ML Kit's blocking wait.
internal interface PlateScanner : AutoCloseable {
    fun scan(frame: Bitmap, rotation: Int): List<Plate>

    companion object {
        // IDs match ScannerEngine.name in Flutter. Never silently substitute a
        // different engine during a comparison.
        fun create(assets: AssetManager, engine: String?): PlateScanner = when (engine) {
            "mlKit" -> MlKitScanner()
            "yoloMlKit" -> YoloScanner(assets) { MlKitScanner() }
            "yoloFastPlate" -> YoloScanner(assets) { FastPlateOcr(assets) }
            else -> throw IllegalArgumentException("Unsupported scanner engine")
        }
    }
}

internal interface PlateOcr : AutoCloseable {
    fun recognize(frame: Bitmap, box: RectF, rotation: Int): String?
}

private fun loadModel(assets: AssetManager, name: String) = OrtSession.SessionOptions().use { options ->
    options.setIntraOpNumThreads(2)
    val model = assets.open("models/$name").use { it.readBytes() }
    OrtEnvironment.getEnvironment().createSession(model, options)
}

private class YoloScanner(assets: AssetManager, createOcr: () -> PlateOcr) : PlateScanner {
    private val env = OrtEnvironment.getEnvironment()
    private val filter = Paint(Paint.FILTER_BITMAP_FLAG)
    private val detectorImage = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
    private val pixels = IntArray(AREA)
    private val rgb = FloatArray(AREA * 3)
    private val detectorInput = ByteBuffer.allocateDirect(rgb.size * 4)
        .order(ByteOrder.nativeOrder()).asFloatBuffer()

    private val detector = loadModel(assets, "yolo-v9-t-512-license-plates-end2end.onnx")
    private val ocr = try {
        createOcr()
    } catch (e: Exception) {
        detector.close()
        throw e
    }

    override fun scan(frame: Bitmap, rotation: Int): List<Plate> {
        // Rotate and letterbox in a single draw. Keep the inverse for full-resolution OCR.
        val scale = SIZE.toFloat() / maxOf(frame.width, frame.height)
        val toDetector = Matrix().apply {
            setTranslate(-frame.width / 2f, -frame.height / 2f)
            postRotate(rotation.toFloat())
            postScale(scale, scale)
            postTranslate(SIZE / 2f, SIZE / 2f)
        }
        val toBuffer = Matrix()
        check(toDetector.invert(toBuffer))
        detectorImage.eraseColor(Color.rgb(114, 114, 114))
        Canvas(detectorImage).drawBitmap(frame, toDetector, filter)
        detectorImage.getPixels(pixels, 0, SIZE, 0, 0, SIZE, SIZE)
        // YOLOv9-t expects normalized, planar RGB (NCHW).
        for (i in pixels.indices) {
            val p = pixels[i]
            rgb[i] = ((p shr 16) and 255) / 255f
            rgb[i + AREA] = ((p shr 8) and 255) / 255f
            rgb[i + 2 * AREA] = (p and 255) / 255f
        }
        detectorInput.rewind()
        detectorInput.put(rgb)
        detectorInput.rewind()
        val boxes = OnnxTensor.createTensor(env, detectorInput, DETECTOR_SHAPE).use { input ->
            detector.run(mapOf("images" to input)).use { output ->
                val rows = (output[0] as OnnxTensor).floatBuffer
                detections(rows, toBuffer, frame.width.toFloat(), frame.height.toFloat())
            }
        }
        return boxes.map { Plate(it, ocr.recognize(frame, it, rotation)) }
    }

    private fun detections(rows: FloatBuffer, toBuffer: Matrix, width: Float, height: Float): List<RectF> {
        // The end-to-end export already performs NMS. Each row is
        // [batch, left, top, right, bottom, class, confidence].
        val candidates = mutableListOf<Pair<Float, RectF>>()
        while (rows.hasRemaining()) {
            val start = rows.position()
            rows.position(start + 7)
            val score = rows[start + 6]
            if (score < 0.25f || rows[start + 5] != 0f) continue
            val box = RectF(rows[start + 1], rows[start + 2], rows[start + 3], rows[start + 4])
            toBuffer.mapRect(box)
            if (box.intersect(0f, 0f, width, height) && box.width() >= 4 && box.height() >= 4) {
                candidates.add(score to box)
            }
        }
        // Bound OCR latency even in a crowded car park.
        return candidates.sortedByDescending { it.first }.take(4).map { it.second }
    }

    override fun close() {
        try {
            ocr.close()
        } finally {
            detector.close()
            detectorImage.recycle()
        }
    }

    private companion object {
        const val SIZE = 512
        const val AREA = SIZE * SIZE
        val DETECTOR_SHAPE = longArrayOf(1, 3, SIZE.toLong(), SIZE.toLong())
    }
}

private class FastPlateOcr(assets: AssetManager) : PlateOcr {
    private val env = OrtEnvironment.getEnvironment()
    private val filter = Paint(Paint.FILTER_BITMAP_FLAG)
    private val ocrImage = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
    private val pixels = IntArray(WIDTH * HEIGHT)
    private val ocrInput = ByteBuffer.allocateDirect(WIDTH * HEIGHT * 3).order(ByteOrder.nativeOrder())
    private val ocr = loadModel(assets, "cct_s_v2_global.onnx")

    override fun recognize(frame: Bitmap, box: RectF, rotation: Int): String? {
        // CCT-S v2 stretches the upright crop to 128x64, interleaved RGB uint8 (NHWC).
        val sideways = rotation == 90 || rotation == 270
        val width = if (sideways) box.height() else box.width()
        val height = if (sideways) box.width() else box.height()
        val toOcr = Matrix().apply {
            setTranslate(-box.centerX(), -box.centerY())
            postRotate(rotation.toFloat())
            postScale(WIDTH / width, HEIGHT / height)
            postTranslate(WIDTH / 2f, HEIGHT / 2f)
        }
        drawCrop(frame, toOcr)
        // YOLO can include the mounting bracket. Trim only if BOTH long white
        // edges are clear. Keep the original box for tilted or low-contrast plates.
        val top = edgeInset(fromTop = true)
        val bottom = edgeInset(fromTop = false)
        if (top != null && bottom != null) {
            val crop = RectF(0f, top, WIDTH.toFloat(), HEIGHT - bottom)
            val toBuffer = Matrix()
            check(toOcr.invert(toBuffer))
            toBuffer.mapRect(box, crop)
            toOcr.postTranslate(0f, -top)
            toOcr.postScale(1f, HEIGHT / crop.height())
            drawCrop(frame, toOcr)
        }
        ocrInput.rewind()
        for (i in 0 until WIDTH * HEIGHT) {
            val p = pixels[i]
            ocrInput.put((p shr 16).toByte())
            ocrInput.put((p shr 8).toByte())
            ocrInput.put(p.toByte())
        }
        ocrInput.rewind()
        return OnnxTensor.createTensor(env, ocrInput, OCR_SHAPE, OnnxJavaType.UINT8).use { input ->
            ocr.run(mapOf("input" to input), setOf("plate")).use { output ->
                decode((output[0] as OnnxTensor).floatBuffer)
            }
        }
    }

    private fun drawCrop(frame: Bitmap, transform: Matrix) {
        Canvas(ocrImage).drawBitmap(frame, transform, filter)
        ocrImage.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)
    }

    private fun edgeInset(fromTop: Boolean): Float? {
        // Look for a dark-to-light step across most of the width, leaving a
        // small margin outside the edge. Never search past the outer quarter.
        val step = if (fromTop) WIDTH else -WIDTH
        var row = if (fromTop) 0 else (HEIGHT - 1) * WIDTH
        for (inset in 0 until HEIGHT / 4) {
            var brighter = 0
            for (x in 0 until WIDTH) {
                val outer = Color.green(pixels[row + x])
                val inner = Color.green(pixels[row + 2 * step + x])
                if (inner - outer > 50) brighter++
            }
            if (brighter > WIDTH * 0.6f) return inset + 0.5f
            row += step
        }
        return null
    }

    private fun decode(scores: FloatBuffer): String? {
        // Ten independent slots, including padding. Repeated characters are significant.
        val text = StringBuilder()
        repeat(10) {
            var best = 0
            var confidence = 0f
            for (index in ALPHABET.indices) {
                val score = scores.get()
                if (score > confidence) {
                    best = index
                    confidence = score
                }
            }
            if (confidence < 0.5f) return null
            text.append(ALPHABET[best])
        }
        return text.toString().trimEnd('_').ifEmpty { null }
    }

    override fun close() {
        ocr.close()
        ocrImage.recycle()
    }

    private companion object {
        const val WIDTH = 128
        const val HEIGHT = 64
        const val ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ_"
        val OCR_SHAPE = longArrayOf(1, HEIGHT.toLong(), WIDTH.toLong(), 3)
    }
}
