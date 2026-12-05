package com.siesta.app.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import com.siesta.app.R

/** Heat theme from CLAUDE.md: flat colour, one cool colour (shade) for rest/good/cleared. */
object S {
    val brand = Color(0xFF6D1530)
    val ground = Color(0xFF2A0806)
    val abg = Color(0xFF110807)
    val surf = Color(0xFF1B0E0B)
    val rule = Color(0xFF33201B)
    val bone = Color(0xFFF3E9DF)
    val ash = Color(0xFFA8968C)
    val c0 = Color(0xFFF2B45A)
    val c1 = Color(0xFFEF7A2A)
    val c2 = Color(0xFFE0401C)
    val c3 = Color(0xFFB0120C)
    val shade = Color(0xFF8DB7B9)

    val baloo = FontFamily(Font(R.font.baloo2_extrabold, FontWeight.ExtraBold))
    val big = TextStyle(fontFamily = baloo, fontWeight = FontWeight.ExtraBold, fontSize = 104.sp, lineHeight = 96.sp, color = bone)
    val h1 = TextStyle(fontFamily = baloo, fontWeight = FontWeight.ExtraBold, fontSize = 34.sp, lineHeight = 36.sp, color = bone)
    val h2 = TextStyle(fontFamily = baloo, fontWeight = FontWeight.ExtraBold, fontSize = 22.sp, lineHeight = 24.sp, color = bone)
    val body = TextStyle(fontSize = 15.sp, lineHeight = 21.sp, color = bone)
    val small = TextStyle(fontSize = 12.5.sp, lineHeight = 17.sp, color = ash)
    val label = TextStyle(fontSize = 11.5.sp, letterSpacing = 1.sp, color = ash)

    fun readiness(score: Int?): Color = when { score == null -> ash; score >= 75 -> shade; score >= 55 -> c0; else -> c2 }
    fun readinessLabel(score: Int) = if (score >= 75) "Good" else if (score >= 55) "Fair" else "Low"
    fun psi(v: Double?): Color = when { v == null -> ash; v >= 9 -> c3; v >= 7 -> c2; v >= 5 -> c1; else -> bone }
}
