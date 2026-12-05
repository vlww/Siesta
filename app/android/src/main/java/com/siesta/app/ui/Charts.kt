package com.siesta.app.ui

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import kotlin.math.max
import kotlin.math.min

private fun DrawScope.label(text: String, x: Float, y: Float, color: Color = S.ash, align: Paint.Align = Paint.Align.LEFT, bold: Boolean = false) {
    drawIntoCanvas {
        it.nativeCanvas.drawText(text, x, y, Paint().apply {
            this.color = color.toArgb(); textSize = 11.5f * density; isAntiAlias = true; textAlign = align
            typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
        })
    }
}

private val dash = PathEffect.dashPathEffect(floatArrayOf(10f, 8f))

/** Risk map: readiness (x) × heat index (y), NWS bands shifted by the readiness rule (prototype rule). */
@Composable
fun RiskMap(score: Int, heatIndex: Int, modifier: Modifier = Modifier) {
    Canvas(modifier.fillMaxWidth().aspectRatio(1.45f)) {
        val d = density
        val l = 34 * d; val r = 8 * d; val t = 8 * d; val b = 26 * d
        val w = size.width; val h = size.height
        fun x(s: Float) = l + (s - 20f) / 80f * (w - l - r)
        fun y(hi: Float) = t + (120f - hi) / 40f * (h - t - b)
        fun edge(e: Float, s: Float) = e - max(0f, 75f - s) * 0.3f
        val zones = listOf(Triple(60f, 90f, S.c0) to 0.16f, Triple(90f, 103f, S.c1) to 0.24f, Triple(103f, 125f, S.c2) to 0.32f, Triple(125f, 160f, S.c3) to 0.5f)
        clipRect(l, t, w - r, h - b) {
            zones.forEach { (z, a) ->
                val p = Path()
                val xs = (20..100 step 5).map { it.toFloat() }
                xs.forEachIndexed { i, s -> if (i == 0) p.moveTo(x(s), y(edge(z.first, s))) else p.lineTo(x(s), y(edge(z.first, s))) }
                xs.reversed().forEach { s -> p.lineTo(x(s), y(edge(z.second, s))) }
                p.close()
                drawPath(p, z.third.copy(alpha = a))
            }
        }
        drawRect(S.rule, Offset(l, t), androidx.compose.ui.geometry.Size(w - l - r, h - t - b), style = Stroke(1f))
        listOf(80, 90, 100, 110, 120).forEach { label("$it°", l - 5 * d, y(it.toFloat()) + 4 * d, align = Paint.Align.RIGHT) }
        listOf(20, 40, 60, 80, 100).forEach { label("$it", x(it.toFloat()), h - b + 15 * d, align = Paint.Align.CENTER) }
        label("readiness →", w - r, h - 1 * d, align = Paint.Align.RIGHT)
        label("heat index °F", l + 5 * d, t + 14 * d)
        label("Caution", w - r - 5 * d, y(84f), S.c0, Paint.Align.RIGHT)
        label("Extreme caution", w - r - 5 * d, y(96f), S.c1, Paint.Align.RIGHT)
        label("Danger", w - r - 5 * d, y(112f), S.c2, Paint.Align.RIGHT)
        val px = x(score.toFloat()); val py = y(min(119f, max(81f, heatIndex.toFloat())))
        drawLine(S.bone.copy(alpha = .6f), Offset(px, py), Offset(px, h - b), 2f, pathEffect = dash)
        drawLine(S.bone.copy(alpha = .6f), Offset(l, py), Offset(px, py), 2f, pathEffect = dash)
        drawCircle(S.abg, 9 * d, Offset(px, py)); drawCircle(S.bone, 9 * d, Offset(px, py), style = Stroke(2.5f * d))
        drawCircle(S.bone, 3.5f * d, Offset(px, py))
    }
}

/** Strain map: core temp est. (x) × heart rate (y), PSI bands 5-7 / 7-9 / 9+, live path. */
@Composable
fun StrainMap(path: List<Triple<Double, Double, Double>>, hrLimit: Int, modifier: Modifier = Modifier) {
    Canvas(modifier.fillMaxWidth().aspectRatio(1.45f)) {
        val d = density
        val l = 36 * d; val r = 8 * d; val t = 8 * d; val b = 26 * d
        val w = size.width; val h = size.height
        val c0 = 36.9f; val c1 = 39.3f; val h0 = 70f; val h1 = 190f
        fun x(c: Float) = l + (c - c0) / (c1 - c0) * (w - l - r)
        fun y(hr: Float) = t + (h1 - hr) / (h1 - h0) * (h - t - b)
        fun hAt(k: Float, c: Float) = 68f + (180f - 68f) * (k / 5f - (c - 37.1f) / (39.5f - 37.1f))
        clipRect(l, t, w - r, h - b) {
            listOf(Triple(5f, 7f, S.c1.copy(alpha = .22f)), Triple(7f, 9f, S.c2.copy(alpha = .32f)), Triple(9f, 14f, S.c3.copy(alpha = .55f))).forEach { (a, bb, col) ->
                val p = Path().apply {
                    moveTo(x(c0), y(hAt(a, c0))); lineTo(x(c1), y(hAt(a, c1))); lineTo(x(c1), y(hAt(bb, c1))); lineTo(x(c0), y(hAt(bb, c0))); close()
                }
                drawPath(p, col)
            }
        }
        drawRect(S.rule, Offset(l, t), androidx.compose.ui.geometry.Size(w - l - r, h - t - b), style = Stroke(1f))
        drawLine(S.c2, Offset(x(38f), t), Offset(x(38f), h - b), 2f, pathEffect = dash)
        drawLine(S.c0, Offset(l, y(hrLimit.toFloat())), Offset(w - r, y(hrLimit.toFloat())), 2f, pathEffect = dash)
        label("38.0 °C", x(38f) + 4 * d, h - b - 6 * d, S.c2)
        label("HR limit $hrLimit", l + 4 * d, y(hrLimit.toFloat()) - 5 * d, S.c0)
        listOf(80, 120, 160).forEach { label("$it", l - 5 * d, y(it.toFloat()) + 4 * d, align = Paint.Align.RIGHT) }
        listOf(37.0, 37.5, 38.0, 38.5, 39.0).forEach { label("%.1f".format(it), x(it.toFloat()), h - b + 15 * d, align = Paint.Align.CENTER) }
        label("core temp, est. °C →", w - r, h - 1 * d, align = Paint.Align.RIGHT)
        label("heart rate", l + 5 * d, t + 14 * d)
        label("very high", w - r - 5 * d, t + 14 * d, S.bone, Paint.Align.RIGHT, bold = true)
        label("moderate", x(38.62f), y(96f), S.c1, bold = true)
        if (path.isNotEmpty()) {
            val p = Path()
            path.forEachIndexed { i, (_, c, hr) ->
                val px = x(c.toFloat()); val py = y(max(h0, hr.toFloat()))
                if (i == 0) p.moveTo(px, py) else p.lineTo(px, py)
            }
            drawPath(p, S.bone.copy(alpha = .85f), style = Stroke(1.8f * d, join = StrokeJoin.Round))
            val (_, c, hr) = path.last()
            val o = Offset(x(c.toFloat()), y(max(h0, hr.toFloat())))
            drawCircle(S.c2, 8 * d, o); drawCircle(S.bone, 8 * d, o, style = Stroke(2 * d))
        }
    }
}

/** Heart rate recovering during a break, against the 110 bpm "cleared" line. */
@Composable
fun RecoveryCurve(hrs: List<Double>, modifier: Modifier = Modifier) {
    Canvas(modifier.fillMaxWidth().aspectRatio(2.8f)) {
        val d = density; val w = size.width; val h = size.height
        val n = max(4, hrs.size)
        fun x(i: Int) = 10 * d + i * (w - 20 * d) / (n - 1)
        fun y(v: Double) = (10 * d + (170 - v) / 80.0 * (h - 30 * d)).toFloat()
        drawLine(S.shade, Offset(0f, y(110.0)), Offset(w, y(110.0)), 2f, pathEffect = dash)
        label("cleared under 110", w - 4 * d, y(110.0) - 6 * d, S.shade, Paint.Align.RIGHT)
        if (hrs.isNotEmpty()) {
            val p = Path()
            hrs.forEachIndexed { i, v -> if (i == 0) p.moveTo(x(i), y(v)) else p.lineTo(x(i), y(v)) }
            drawPath(p, S.bone, style = Stroke(2.5f * d))
            drawCircle(if (hrs.last() < 110) S.shade else S.c1, 6 * d, Offset(x(hrs.size - 1), y(hrs.last())))
        }
    }
}
