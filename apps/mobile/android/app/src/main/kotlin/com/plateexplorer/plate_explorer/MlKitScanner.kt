package com.plateexplorer.plate_explorer

import android.graphics.Bitmap
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.RectF
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions

// Used either on the whole frame or as the OCR stage after YOLO.
internal class MlKitScanner : PlateScanner, PlateOcr {
    private val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)

    private fun candidates(bitmap: Bitmap, rotation: Int): List<Plate> {
        val image = InputImage.fromBitmap(bitmap, rotation)
        val result = Tasks.await(recognizer.process(image))
        // Keep unrelated scene text off the overlay and the platform channel.
        // PlateReader in Dart handles the exact Swedish alphabet and streaks.
        return result.textBlocks.flatMap { it.lines }.mapNotNull { line ->
            // ML Kit can insert spaces between digits even on a single line.
            val text = line.text.filterNot { it.isWhitespace() }
            if (!candidate.matches(text)) return@mapNotNull null
            Plate(RectF(line.boundingBox ?: return@mapNotNull null), text)
        }
    }

    override fun scan(frame: Bitmap, rotation: Int): List<Plate> {
        // ML Kit reports upright coordinates. CameraX expects the raw buffer.
        val sideways = rotation == 90 || rotation == 270
        val width = if (sideways) frame.height else frame.width
        val height = if (sideways) frame.width else frame.height
        val toBuffer = Matrix().apply {
            setTranslate(-width / 2f, -height / 2f)
            postRotate(-rotation.toFloat())
            postTranslate(frame.width / 2f, frame.height / 2f)
        }
        return candidates(frame, rotation).onEach { toBuffer.mapRect(it.bounds) }
    }

    override fun readPlate(frame: Bitmap, box: RectF, rotation: Int) =
        Plate(box, recognize(frame, box, rotation))

    fun recognize(frame: Bitmap, box: RectF, rotation: Int): String? {
        // Keep the original aspect ratio and a small margin around the text.
        val crop = Rect()
        box.roundOut(crop)
        // ML Kit requires both dimensions to be at least 32 pixels.
        val shortSide = minOf(crop.width(), crop.height())
        val margin = maxOf(shortSide / 10, 32 - shortSide)
        crop.inset(-margin, -margin)
        if (!crop.intersect(0, 0, frame.width, frame.height)) return null
        if (minOf(crop.width(), crop.height()) < 32) return null
        val image = Bitmap.createBitmap(frame, crop.left, crop.top, crop.width(), crop.height())
        return try {
            candidates(image, rotation).firstOrNull()?.text
        } finally {
            if (image !== frame) image.recycle()
        }
    }

    override fun close() = recognizer.close()

    private companion object {
        val candidate = Regex("""[A-Z]{3}-?[0-9]{2}[0-9A-Z]""", RegexOption.IGNORE_CASE)
    }
}
