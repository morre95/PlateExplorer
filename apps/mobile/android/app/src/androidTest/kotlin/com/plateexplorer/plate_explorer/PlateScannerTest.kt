package com.plateexplorer.plate_explorer

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PlateScannerTest {
    private val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
    private val engines = listOf("mlKit", "yoloMlKit", "yoloFastPlate", "yoloPerspective")

    @Test
    fun perspectiveReadsSlantedPlateAndReportsCorners() {
        PlateScanner.create(assets, "yoloPerspective").use { scanner ->
            val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
            val source = floatArrayOf(392f, 376f, 808f, 376f, 808f, 464f, 392f, 464f)
            val expected = floatArrayOf(397f, 360f, 794f, 393f, 786f, 466f, 410f, 457f)
            val warp = Matrix()
            assertTrue(warp.setPolyToPoly(source, 0, expected, 0, 4))
            val canvas = Canvas(frame)
            canvas.concat(warp)
            drawTestPlate(canvas, 600f, 420f, "ABC 12X")
            val result = scanner.scan(frame, 0).single()
            assertEquals(result.rejection, "ABC12X", result.text)
            val corners = requireNotNull(result.corners)
            for (i in expected.indices) assertEquals("corner $i", expected[i], corners[i], 10f)
        }
    }

    @Test
    fun perspectiveRejectsBlankPlateBeforeOcr() {
        val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
        drawTestPlate(Canvas(frame), 600f, 420f, "ABC 123")
        Canvas(frame).drawRect(430f, 380f, 803f, 460f, Paint().apply { color = Color.WHITE })
        // Supply a known detection so a YOLO miss cannot make this test pass.
        FastPlateOcr(assets, rectify = true).use { ocr ->
            val box = RectF(375f, 355f, 825f, 485f)
            val plate = ocr.readPlate(frame, box, 0)
            assertEquals(null, plate.candidate)
            assertEquals("quality", plate.rejection)
            assertEquals(8, plate.corners?.size)
            frame.eraseColor(Color.GRAY)
            assertEquals("corners", ocr.readPlate(frame, box, 0).rejection)
            val tiny = RectF(100f, 100f, 140f, 110f)
            assertEquals("quality", ocr.readPlate(frame, tiny, 0).rejection)
        }
    }

    @Test
    fun blankFrameAndUnrelatedTextHaveNoDetections() {
        for (engine in engines) PlateScanner.create(assets, engine).use { scanner ->
            val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
            frame.eraseColor(Color.GRAY)
            assertTrue(engine, scanner.scan(frame, 0).isEmpty())
            Canvas(frame).drawText("PARKING", 400f, 350f, Paint().apply { textSize = 72f })
            assertTrue(engine, scanner.scan(frame, 0).isEmpty())
        }
    }

    @Test
    fun onlyFullFrameMlKitReadsPlainPlateText() {
        for (engine in engines) PlateScanner.create(assets, engine).use { scanner ->
            val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
            frame.eraseColor(Color.WHITE)
            Canvas(frame).drawText("ABC 123", 400f, 350f, Paint().apply { textSize = 72f })
            val results = scanner.scan(frame, 0)
            if (engine == "mlKit") {
                assertEquals("ABC123", results.single().text)
            } else {
                assertTrue(engine, results.isEmpty())
            }
        }
    }

    @Test
    fun readsUprightAndRotatedPlates() {
        for (engine in engines) PlateScanner.create(assets, engine).use { scanner ->
            for (scale in listOf(1f, 0.6f, 0.35f)) {
                for (rotation in listOf(0, 90, 180, 270)) {
                    checkPlate(scanner, scale, rotation, engine)
                }
            }
        }
    }

    @Test(expected = IllegalArgumentException::class)
    fun unavailableEngineCannotStart() {
        PlateScanner.create(assets, "custom")
    }

    @Test
    fun mlKitHandlesSmallCropsAtImageEdges() {
        val frame = Bitmap.createBitmap(320, 180, Bitmap.Config.ARGB_8888)
        frame.eraseColor(Color.GRAY)
        MlKitScanner().use { scanner ->
            assertEquals(null, scanner.recognize(frame, RectF(0f, 0f, 60f, 12f), 0))
            assertEquals(null, scanner.recognize(frame, RectF(306f, 120f, 320f, 180f), 90))
        }
    }

    private fun checkPlate(scanner: PlateScanner, scale: Float, rotation: Int, engine: String) {
        val sideways = rotation == 90 || rotation == 270
        val width = if (sideways) 720 else 1280
        val height = if (sideways) 1280 else 720
        val number = if (sideways) "ABC 12X" else "ABC 123"
        val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
        val x = width / 2f - 44
        val y = height * 0.62f
        val toBuffer = Matrix().apply {
            setScale(scale, scale, x, y)
            postTranslate(-width / 2f, -height / 2f)
            postRotate(-rotation.toFloat())
            postTranslate(frame.width / 2f, frame.height / 2f)
        }
        val canvas = Canvas(frame)
        canvas.concat(toBuffer)
        val expected = drawTestPlate(canvas, x, y, number)
        toBuffer.mapRect(expected)

        val sample = "$engine, scale=$scale, rotation=$rotation"
        val results = scanner.scan(frame, rotation)
        assertEquals(sample, 1, results.size)
        val plate = results.single()
        assertEquals("$sample, rejection=${plate.rejection}", number.replace(" ", ""), plate.text)
        if (engine == "yoloFastPlate" || engine == "yoloPerspective") {
            assertEquals(6, plate.scores.size)
            assertTrue(plate.scores.all { it in 0f..1f })
        }
        if (engine == "yoloPerspective") assertEquals(8, plate.corners?.size)
        val box = plate.bounds
        val overlap = RectF(box)
        assertTrue(sample, overlap.intersect(expected))
        val intersection = overlap.width() * overlap.height()
        val area = expected.width() * expected.height()
        val union = box.width() * box.height() + area - intersection
        if (engine == "mlKit") {
            // ML Kit draws the text line, which is smaller than the plate.
            assertTrue(sample, expected.contains(box.centerX(), box.centerY()))
            assertTrue(sample, intersection / union > 0.4f)
        } else if (engine == "yoloMlKit") {
            assertTrue("Plate clipped at $sample", intersection / area > 0.95f)
            assertTrue("YOLO box at $sample: $box", intersection / union > 0.5f)
        } else {
            assertTrue("Plate clipped at $sample", intersection / area > 0.95f)
            assertTrue("Box at $sample: $box vs $expected", intersection / union > 0.75f)
        }
    }

    // Render a fictitious EU-style plate in memory. No permission or camera input required.
    private fun drawTestPlate(canvas: Canvas, x: Float, y: Float, number: String): RectF {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        canvas.drawColor(Color.rgb(85, 95, 105))
        canvas.translate(x, y)
        paint.color = Color.rgb(30, 32, 35)
        canvas.drawRoundRect(-252f, -68f, 252f, 70f, 12f, 12f, paint)
        paint.color = Color.BLACK
        canvas.drawRoundRect(-215f, -50f, 215f, 50f, 8f, 8f, paint)
        paint.color = Color.WHITE
        canvas.drawRoundRect(-208f, -44f, 208f, 44f, 5f, 5f, paint)
        paint.color = Color.rgb(0, 50, 150)
        canvas.drawRect(-206f, -42f, -174f, 42f, paint)
        paint.typeface = Typeface.create("sans-serif", Typeface.BOLD)
        paint.textAlign = Paint.Align.CENTER
        paint.textSize = 25f
        paint.color = Color.WHITE
        canvas.drawText("S", -190f, 30f, paint)
        paint.color = Color.BLACK
        paint.textSize = 86f
        paint.textScaleX = 348f / paint.measureText(number)
        canvas.drawText(number, 16f, 31f, paint)
        return RectF(x - 208, y - 44, x + 208, y + 44)
    }
}
