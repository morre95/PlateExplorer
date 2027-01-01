package com.plateexplorer.plate_explorer

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import kotlin.math.abs

// Local refinement of the YOLO box for light, single-row plates. Coordinates
// are estimated on a small upright image, but OCR samples the original frame.
internal class PlateRectifier : AutoCloseable {
    private val sample = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888)
    private val canvas = Canvas(sample)
    private val pixels = IntArray(W * H)
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val histogram = IntArray(256)
    private val top = IntArray(W)
    private val bottom = IntArray(W)
    private val left = IntArray(H)
    private val right = IntArray(H)

    // The supplied transform maps the original box into a unit square.
    fun corners(frame: Bitmap, toUnit: Matrix): FloatArray? {
        val toSample = Matrix(toUnit).apply {
            postScale(W - 16f, H - 12f)
            postTranslate(8f, 6f)
        }
        sample.eraseColor(Color.BLACK)
        canvas.drawBitmap(frame, toSample, paint)
        sample.getPixels(pixels, 0, W, 0, 0, W, H)
        histogram.fill(0)
        for (p in pixels) histogram[Color.green(p)]++
        val dark = percentile(10)
        val light = percentile(90)
        if (light - dark < 45) return null
        val threshold = dark + (light - dark) * 2 / 3

        // Collect the outer silhouette, including a blue EU band at the left.
        top.fill(-1)
        bottom.fill(-1)
        left.fill(-1)
        right.fill(-1)
        for (y in 0 until H) for (x in 0 until W) {
            val p = pixels[y * W + x]
            val blueBand = x < W / 4 && Color.blue(p) > 90 &&
                Color.blue(p) > 2 * Color.red(p) && Color.blue(p) > 1.5f * Color.green(p)
            if (Color.green(p) < threshold && !blueBand) continue
            if (top[x] == -1) top[x] = y
            bottom[x] = y + 1
            if (left[y] == -1) left[y] = x
            right[y] = x + 1
        }

        val upper = fit(top, W / 2) ?: return null
        val lower = fit(bottom, W / 2) ?: return null
        val height = lower.at(W / 2f) - upper.at(W / 2f)
        if (height < H * 0.3f) return null
        val support = (height * 0.45f).toInt()
        val start = fit(left, support) ?: return null
        val end = fit(right, support) ?: return null
        val points = FloatArray(8)
        // Intersect y = a*x + b with x = c*y + d, clockwise from top left.
        fun corner(i: Int, horizontal: Line, vertical: Line) {
            val x = vertical.at(horizontal.offset) / (1f - horizontal.slope * vertical.slope)
            points[i] = x
            points[i + 1] = horizontal.at(x)
        }
        corner(0, upper, start)
        corner(2, upper, end)
        corner(4, lower, end)
        corner(6, lower, start)
        // Reject clipped, collapsed or implausibly narrow quadrilaterals.
        for (i in 0..6 step 2) {
            if (points[i] !in 1f..(W - 1f) || points[i + 1] !in 1f..(H - 1f)) return null
        }
        if (minOf(points[2] - points[0], points[4] - points[6]) < W * 0.55f ||
            minOf(points[7] - points[1], points[5] - points[3]) < H * 0.25f) return null
        val inverse = Matrix()
        if (!toSample.invert(inverse)) return null
        inverse.mapPoints(points)
        if (points.indices.any { points[it] !in 0f..(if (it % 2 == 0) frame.width else frame.height).toFloat() }) {
            return null
        }
        return points
    }

    private fun percentile(percent: Int): Int {
        var count = 0
        for (i in histogram.indices) {
            count += histogram[i]
            if (100 * count >= W * H * percent) return i
        }
        return 255
    }

    private data class Line(val slope: Float, val offset: Float) {
        fun at(x: Float) = slope * x + offset
    }

    // Sample pairs deterministically, then refit the best-supported edge
    // using least squares. Ignore isolated highlights and the plate holder.
    private fun fit(values: IntArray, minimum: Int): Line? {
        var best: Line? = null
        var support = minimum - 1
        val stride = values.size / 24
        for (i in values.indices step stride) {
            if (values[i] < 0) continue
            for (j in i + 3 * stride until values.size step stride) {
                if (values[j] < 0) continue
                val slope = (values[j] - values[i]).toFloat() / (j - i)
                if (abs(slope) > 0.8f) continue
                val offset = values[i] - slope * i
                var count = 0
                for (k in values.indices) {
                    if (values[k] >= 0 && abs(values[k] - (slope * k + offset)) <= 2f) count++
                }
                if (count > support) {
                    support = count
                    best = Line(slope, offset)
                }
            }
        }
        val line = best ?: return null
        var x = 0f
        var y = 0f
        var xx = 0f
        var xy = 0f
        for (k in values.indices) {
            val v = values[k]
            if (v < 0 || abs(v - line.at(k.toFloat())) > 2f) continue
            x += k
            y += v
            xx += k * k
            xy += k * v
        }
        val slope = (support * xy - x * y) / (support * xx - x * x)
        return Line(slope, (y - slope * x) / support)
    }

    override fun close() = sample.recycle()

    private companion object {
        const val W = 256
        const val H = 96
    }
}
