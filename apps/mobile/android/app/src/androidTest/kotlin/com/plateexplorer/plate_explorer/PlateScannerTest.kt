package com.plateexplorer.plate_explorer

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class PlateScannerTest {
    private val assets = InstrumentationRegistry.getInstrumentation().targetContext.assets
    private val engines = listOf("yoloFastPlate", "yoloPerspective")

    @Test
    fun dealerMarkerRequiresGreenTwoRowPlateAndStandardRemainder() {
        val green = IntArray(100) { Color.rgb(0, 145, 90) }
        assertTrue(hasDealerMarker("MLBM880", 100f, 115f, green))
        assertTrue(hasDealerMarker("MLBM36U", 115f, 100f, green))
        assertFalse(hasDealerMarker("MLBM880", 420f, 100f, green))
        assertFalse(hasDealerMarker("MLBM880", 100f, 420f, green))
        assertFalse(hasDealerMarker("MLBM88O", 100f, 115f, green))
        assertFalse(hasDealerMarker("MLB880", 100f, 115f, green))
        assertFalse(hasDealerMarker("MLBM880", 100f, 115f, IntArray(100) { Color.WHITE }))
    }

    @Test
    fun readsNordicPlatePhotosWithoutRectification() {
        val photos = InstrumentationRegistry.getInstrumentation().context.assets
        val expected = mapOf(
            "SE-07" to "7TECKEN", "SE-08" to "TECKEN", "SE-09" to "TECKEN", "SE-10" to "TECKEN",
            "SE-15" to "7TECKEN", "SE-16" to "TECKEN", "SE-21" to "MLB880", "SE-22" to "MLB880",
            "SE-23" to "MLB36U", "SE-24" to "MLB36U", "FI-25" to "KLM387", "FI-26" to "NBB620",
            "NO-27" to "ST38026", "NO-28" to "EK76832"
        )
        PlateScanner.create(assets, "yoloFastPlate").use { scanner ->
            for ((id, number) in expected) {
                val frame = photos.open("$id.jpg").use { BitmapFactory.decodeStream(it) }
                try {
                    val plate = scanner.scan(frame, 0).single()
                    assertEquals(id, number, plate.text)
                    assertEquals(id, number, plate.candidate)
                    assertEquals(id, number.length, plate.scores.size)
                } finally {
                    frame.recycle()
                }
            }
        }
    }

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
    fun plainTextWithoutAPlateIsIgnored() {
        for (engine in engines) PlateScanner.create(assets, engine).use { scanner ->
            val frame = Bitmap.createBitmap(1280, 720, Bitmap.Config.ARGB_8888)
            frame.eraseColor(Color.WHITE)
            Canvas(frame).drawText("ABC 123", 400f, 350f, Paint().apply { textSize = 72f })
            assertTrue(engine, scanner.scan(frame, 0).isEmpty())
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

    @Test
    fun unavailableEnginesCannotStart() {
        for (engine in listOf("custom", "customOcr", "mlKit", "yoloMlKit")) {
            assertThrows(engine, IllegalArgumentException::class.java) {
                PlateScanner.create(assets, engine).close()
            }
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
        assertEquals(6, plate.scores.size)
        assertTrue(plate.scores.all { it in 0f..1f })
        if (engine == "yoloPerspective") {
            assertEquals(8, plate.corners?.size)
        } else {
            assertEquals(null, plate.corners)
        }
        val box = plate.bounds
        val overlap = RectF(box)
        assertTrue(sample, overlap.intersect(expected))
        val intersection = overlap.width() * overlap.height()
        val area = expected.width() * expected.height()
        val union = box.width() * box.height() + area - intersection
        assertTrue("Plate clipped at $sample", intersection / area > 0.95f)
        assertTrue("Box at $sample: $box vs $expected", intersection / union > 0.75f)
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
