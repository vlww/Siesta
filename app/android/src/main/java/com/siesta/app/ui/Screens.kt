package com.siesta.app.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.siesta.app.AppViewModel
import com.siesta.app.band.ReplayBandSource
import com.siesta.app.band.SensorBioBandSource
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter

// ------------------------------------------------------------------ shared bits
@Composable
fun Btn(text: String, modifier: Modifier = Modifier, bg: Color = S.bone, fg: Color = S.abg, enabled: Boolean = true, onClick: () -> Unit) {
    Box(
        modifier.background(if (enabled) bg else bg.copy(alpha = .4f), RoundedCornerShape(3.dp))
            .clickable(enabled = enabled, onClick = onClick).padding(horizontal = 18.dp, vertical = 13.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = fg, fontWeight = FontWeight.SemiBold, fontSize = 16.sp) }
}

@Composable
fun GhostBtn(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(
        modifier.border(BorderStroke(1.dp, S.rule), RoundedCornerShape(3.dp)).clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) { Text(text, color = S.bone, fontWeight = FontWeight.SemiBold, fontSize = 15.sp) }
}

@Composable
fun Rule() = HorizontalDivider(color = S.rule, thickness = 1.dp)

@Composable
fun Top(title: String, sub: String) {
    Row(Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 10.dp), verticalAlignment = Alignment.Bottom) {
        Text(title, style = S.h1, modifier = Modifier.weight(1f))
        Text(sub, style = S.small)
    }
}

@Composable
fun Screen(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 10.dp), content = content)
}

private fun fmtDate(d: String?): String = runCatching {
    LocalDate.parse(d, DateTimeFormatter.BASIC_ISO_DATE).format(DateTimeFormatter.ofPattern("EEE, MMM d"))
}.getOrDefault("–")

private fun hm(m: Double?) = if (m == null || m.isNaN()) "–" else "${(m / 60).toInt()}h ${"%02d".format((m % 60).toInt())}m"
private fun JSONObject.intOrNull(k: String): Int? = if (isNull(k)) null else optInt(k)
private fun JSONObject.dOrNull(k: String): Double? = if (isNull(k)) null else optDouble(k)

@Composable
private fun ErrorNote(vm: AppViewModel) {
    vm.error?.let { Text(it, style = S.small.copy(color = S.c1), modifier = Modifier.padding(vertical = 8.dp)) }
}

// ------------------------------------------------------------------ TODAY
@Composable
fun TodayScreen(vm: AppViewModel) = Screen {
    val me = vm.me
    Top("Today", if (me != null) "last night ${fmtDate(me.optString("date"))}" else "")
    ErrorNote(vm)
    if (me == null) { Text("Loading your readiness…", style = S.body); return@Screen }
    val score = me.intOrNull("score")
    if (score == null) { Text("Fewer than 3 nights recorded, so Siesta doesn't know your normal yet.", style = S.body); return@Screen }
    val sick = me.optBoolean("sick")
    val plan = me.optJSONObject("plan")
    val eff = plan?.optDouble("effective_heat_index_f") ?: vm.heatIndex.toDouble()
    if (sick) {
        Column(Modifier.fillMaxWidth().background(S.surf).padding(12.dp)) {
            Text("Possible illness", style = S.body.copy(fontWeight = FontWeight.Bold))
            Text("Resting heart rate and breathing rate are both well above normal. No heavy heat work today.", style = S.body)
        }
        Spacer(Modifier.height(12.dp))
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("$score", style = S.big.copy(color = S.readiness(score)))
        Spacer(Modifier.width(16.dp))
        Column {
            Text("HEAT READINESS", style = S.label)
            Text("${S.readinessLabel(score)}, plan for ${Math.round(eff)} °F", style = S.h2)
            Text(if (score < 75) "Last night pushes today's ${vm.heatIndex} °F up by ${Math.round(eff - vm.heatIndex)}°." else "Rested enough to plan for the forecast as is.", style = S.small)
        }
    }
    Spacer(Modifier.height(8.dp)); Rule()
    RiskMap(score, vm.heatIndex, Modifier.padding(vertical = 8.dp))
    Rule()
    Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("Heat index ", style = S.small); Text("${vm.heatIndex} °F", style = S.body.copy(fontWeight = FontWeight.Bold))
        Spacer(Modifier.weight(1f))
        Text("Now", style = S.small.copy(color = S.bone), modifier = Modifier.clickable { vm.useHeatSource(false) }.padding(8.dp))
        Text("July preview", style = S.small.copy(color = S.bone), modifier = Modifier.clickable { vm.useHeatSource(true) }.padding(8.dp))
    }
    Slider(
        value = vm.heatIndex.toFloat(), onValueChange = { vm.setHeat(it.toInt()) }, valueRange = 82f..118f,
        colors = SliderDefaults.colors(thumbColor = S.c1, activeTrackColor = S.c1, inactiveTrackColor = S.rule),
    )
    Text(vm.heatLabel, style = S.small)
    Spacer(Modifier.height(16.dp))
    val zone = plan?.optString("zone") ?: ""
    val work = plan?.intOrNull("work_min"); val rest = plan?.intOrNull("rest_min")
    Text(if (sick) "Light duty in the shade only" else if (work != null) "$zone: work $work min, rest $rest" else "$zone: light duty only", style = S.h2)
    if (work != null && rest != null && !sick) {
        val zc = when (zone) { "Caution" -> S.c0; "Extreme caution" -> S.c1; "Danger" -> S.c2; else -> S.c3 }
        Row(Modifier.fillMaxWidth().height(28.dp).padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            var t = 0; var k = 0
            while (t < 240) {
                val len = minOf(if (k % 2 == 1) rest else work, 240 - t)
                Box(Modifier.weight(len.toFloat()).height(28.dp).background(if (k % 2 == 1) S.shade else zc))
                t += len; k++
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            Text("1 pm", style = S.small); Spacer(Modifier.weight(1f)); Text("3 pm", style = S.small); Spacer(Modifier.weight(1f)); Text("5 pm", style = S.small)
        }
    }
    Text("NWS heat-index bands. The readiness shift and work/rest splits are prototype rules, not an official standard.", style = S.small, modifier = Modifier.padding(top = 6.dp))
    Text("Why $score", style = S.h2, modifier = Modifier.padding(top = 18.dp, bottom = 6.dp))
    val drv = me.optJSONArray("drivers")
    if (drv != null) for (i in 0 until drv.length()) {
        val d = drv.getJSONObject(i)
        val name = d.optString("name"); val isSleep = name == "Sleep"
        val v = if (isSleep) hm(d.dOrNull("value")) else "${d.opt("value")} ${d.optString("unit")}"
        val n = if (isSleep) hm(d.dOrNull("normal")) else "${d.opt("normal")} ${d.optString("unit")}"
        Row(Modifier.fillMaxWidth().padding(vertical = 3.dp)) {
            Text(name, style = S.body, modifier = Modifier.weight(1f))
            Text(v, style = S.body.copy(fontWeight = FontWeight.SemiBold, color = if (d.optBoolean("worse")) S.c1 else S.bone))
            Text(n, style = S.body.copy(color = S.ash), modifier = Modifier.width(90.dp), textAlign = androidx.compose.ui.text.style.TextAlign.End)
        }
    }
    Text("Right column: your normal, from your other nights.", style = S.small)
    Spacer(Modifier.height(16.dp))
    Btn("Start shift", Modifier.fillMaxWidth()) { vm.startShift() }
    Spacer(Modifier.height(24.dp))
}

// ------------------------------------------------------------------ LIVE
@Composable
fun LiveScreen(vm: AppViewModel) = Screen {
    val l = vm.live
    Top("Live", if (vm.shiftRunning) (if (vm.connected) "connected" else "connecting…") else "")
    val src = when {
        !vm.shiftRunning -> "No shift running"
        l.source == "replay" || vm.bandLabel.startsWith("Replay") -> vm.bandLabel.uppercase()
        else -> "LIVE · SENSOR BIO BAND"
    }
    Text(src, style = S.label.copy(color = if (src.startsWith("REPLAY")) S.c1 else S.shade))
    Spacer(Modifier.height(6.dp))
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(l.psi?.let { "%.1f".format(it) } ?: "–", style = S.big.copy(color = S.psi(l.psi)))
        Spacer(Modifier.width(16.dp))
        Column {
            Text("STRAIN INDEX, 0–10", style = S.label)
            Text("${l.psiBand ?: "–"} strain", style = S.h2)
            Text(l.minute?.let { "minute ${it.toInt()}" } ?: "no readings yet", style = S.small)
        }
    }
    Spacer(Modifier.height(8.dp)); Rule()
    StrainMap(l.path, l.hrLimit, Modifier.padding(vertical = 8.dp))
    Rule()
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp)) {
        Stat("Core, est.", l.core?.let { "%.2f°".format(it) } ?: "–", if ((l.core ?: 0.0) >= 38) S.c2 else S.bone, Modifier.weight(1f))
        Stat("Heart rate", l.hr?.let { "${it.toInt()}" } ?: "–", if ((l.hr ?: 0.0) > l.hrLimit) S.c2 else S.bone, Modifier.weight(1f))
        Stat("HR limit", "${l.hrLimit}", S.bone, Modifier.weight(1f))
    }
    Rule()
    val eta = l.eta
    val (headline, detail, col) = when {
        !vm.shiftRunning || l.path.isEmpty() -> Triple("Not started", "Start a shift to stream heart rate.", S.ash)
        l.status == "break" -> Triple("On a break", "Recovering in the shade.", S.shade)
        (l.core ?: 0.0) >= 38 -> Triple("Over 38.0 °C core (est.)", "Above the limit for workers not used to heat.", S.c2)
        eta != null && eta <= 10 -> Triple("38.0 °C in about ${maxOf(1, Math.round(eta).toInt())} min (est.)", "Core temp, est., is rising.", if (eta <= 5) S.c2 else S.c1)
        else -> Triple("Holding steady", "Not on track to reach a limit.", S.bone)
    }
    Text(headline, style = S.h2.copy(color = col), modifier = Modifier.padding(top = 10.dp))
    Text(detail, style = S.body)
    Spacer(Modifier.height(14.dp))
    if (!vm.shiftRunning) {
        if (!vm.useBand) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                ReplayBandSource.RIDE_NAMES.forEach { (k, name) ->
                    Text(name, style = S.small.copy(color = if (vm.ride == k) S.bone else S.ash, fontWeight = if (vm.ride == k) FontWeight.Bold else FontWeight.Normal),
                        modifier = Modifier.border(1.dp, if (vm.ride == k) S.bone else S.rule, RoundedCornerShape(3.dp)).clickable { vm.ride = k }.padding(horizontal = 10.dp, vertical = 7.dp))
                }
            }
            Spacer(Modifier.height(10.dp))
        }
        Btn(if (vm.useBand) "Start shift with band" else "Start shift (replay)", Modifier.fillMaxWidth()) { vm.startShift() }
    } else {
        GhostBtn("Stop shift", Modifier.fillMaxWidth()) { vm.stopShift() }
    }
    Text(
        if (vm.useBand) "Heart rate streams from the band to the Siesta backend, which runs the alert rule every minute."
        else "Replay plays a real recorded gym ride, one minute per step, through the same alert rule as the band.",
        style = S.small, modifier = Modifier.padding(top = 8.dp),
    )
    Spacer(Modifier.height(24.dp))
}

@Composable
private fun Stat(label: String, value: String, color: Color, modifier: Modifier) = Column(modifier) {
    Text(label, style = S.small)
    Text(value, style = S.h1.copy(color = color))
}

// ------------------------------------------------------------------ CREW
@Composable
fun CrewScreen(vm: AppViewModel) = Screen {
    val c = vm.crew
    Top("Crew", "latest night each")
    ErrorNote(vm)
    if (c == null) { Text("Loading…", style = S.body); return@Screen }
    val ws = c.optJSONArray("wearers") ?: return@Screen
    val list = (0 until ws.length()).map { ws.getJSONObject(it) }.sortedWith(
        compareBy<JSONObject> { it.isNull("score") }.thenByDescending { it.optBoolean("sick") }.thenBy { it.optInt("score") })
    var low = 0; var fair = 0; var good = 0; var na = 0
    list.forEach { val s = it.intOrNull("score"); when { s == null -> na++; s >= 75 -> good++; s >= 55 -> fair++; else -> low++ } }
    Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), horizontalArrangement = Arrangement.spacedBy(24.dp)) {
        Tally("$low", "low", S.c2); Tally("$fair", "fair", S.c0); Tally("$good", "good", S.shade); Tally("$na", "no baseline", S.ash)
    }
    Rule()
    list.forEach { w ->
        val s = w.intOrNull("score")
        Row(Modifier.fillMaxWidth().padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(s?.toString() ?: "–", style = S.h1.copy(color = S.readiness(s)), modifier = Modifier.width(64.dp))
            Column(Modifier.weight(1f)) {
                Row {
                    Text(if (w.optBoolean("me")) "You" else w.optString("label"), style = S.body.copy(fontWeight = FontWeight.SemiBold))
                    if (w.optBoolean("sick")) Text(" · sick-day flag", style = S.small.copy(color = Color(0xFFFF8A66), fontWeight = FontWeight.SemiBold))
                }
                Text(if (s != null) fmtDate(w.optString("date")) else "${w.optInt("nights")} nights recorded, needs 3", style = S.small)
            }
            val dev = w.optJSONObject("device")
            if (dev != null && !dev.isNull("battery")) Text("band ${dev.optInt("battery")}%", style = S.small)
        }
        Rule()
    }
    Text("Wearers anonymized. Sick-day flags first, then lowest readiness. ${if (c.optString("source") == "live") "Live from Sensor Bio." else "From exported data."}", style = S.small, modifier = Modifier.padding(top = 8.dp))
    Spacer(Modifier.height(24.dp))
}

@Composable
private fun Tally(n: String, label: String, color: Color) = Column {
    Text(n, style = S.h1.copy(color = color, fontSize = 40.sp, lineHeight = 40.sp))
    Text(label, style = S.small)
}

// ------------------------------------------------------------------ YOU
@Composable
fun YouScreen(vm: AppViewModel, requestBluetooth: (() -> Unit) -> Unit) = Screen {
    Top("You", "settings")
    Field("Age", vm.age.toString(), KeyboardType.Number) { v -> v.toIntOrNull()?.let { if (it in 10..99) vm.age = it } }
    Text("Heart-rate limit: ${180 - vm.age} bpm (180 minus age).", style = S.small)
    Field("Emergency contact", vm.contact) { vm.contact = it }
    Text("The phone number lives on the backend (EMERGENCY_CONTACT_NUMBER), never in the app.", style = S.small)
    Field("Buddy for alerts", vm.buddy) { vm.buddy = it }
    Field("Siesta backend", vm.backendUrl, KeyboardType.Uri) { vm.backendUrl = it.trim() }
    Spacer(Modifier.height(10.dp))
    Btn("Save", Modifier.fillMaxWidth()) { vm.saveSettings() }

    Text("Your band", style = S.h2, modifier = Modifier.padding(top = 24.dp, bottom = 8.dp))
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text("Heart rate source", style = S.body, modifier = Modifier.weight(1f))
        listOf(false to "Replay", true to "Sensor Bio band").forEach { (v, name) ->
            Text(name, style = S.small.copy(color = if (vm.useBand == v) S.bone else S.ash, fontWeight = if (vm.useBand == v) FontWeight.Bold else FontWeight.Normal),
                modifier = Modifier.padding(start = 6.dp).border(1.dp, if (vm.useBand == v) S.bone else S.rule, RoundedCornerShape(3.dp))
                    .clickable { vm.useBand = v; vm.saveSettings() }.padding(horizontal = 10.dp, vertical = 7.dp))
        }
    }
    if (!SensorBioBandSource.AVAILABLE) {
        Text("This build has no Sensor Bio SDK (Replay only).", style = S.small.copy(color = S.c1), modifier = Modifier.padding(top = 6.dp))
    } else {
        val pairing by vm.sensorBio.pairing.collectAsState()
        Text(vm.bandStatus.ifEmpty { vm.sensorBio.state.value.toString() }, style = S.small, modifier = Modifier.padding(vertical = 6.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            GhostBtn("Sign in") { vm.signInBand() }
            GhostBtn("Pair band") { requestBluetooth { vm.sensorBio.beginPairing() } }
            if (pairing.phase != "idle") GhostBtn("Done") { vm.sensorBio.endPairing() }
        }
        if (pairing.message.isNotEmpty()) Text(pairing.message, style = S.body, modifier = Modifier.padding(top = 8.dp))
        pairing.devices.forEach { (mac, name) ->
            Text("$name  ·  $mac", style = S.body, modifier = Modifier.fillMaxWidth().clickable { vm.sensorBio.selectDevice(mac) }.padding(vertical = 10.dp))
            Rule()
        }
        Text("Quit the official Sensor Bio app while pairing: one Bluetooth app at a time.", style = S.small, modifier = Modifier.padding(top = 6.dp))
    }

    Text("Demo", style = S.h2, modifier = Modifier.padding(top = 24.dp, bottom = 8.dp))
    GhostBtn("Simulate a collapse", Modifier.fillMaxWidth()) { vm.onCollapse() }
    Text("Collapse detection uses the phone's accelerometer: a hard impact (over 3 g), then 5 s without movement.", style = S.small, modifier = Modifier.padding(top = 6.dp))
    Spacer(Modifier.height(24.dp))
}

@Composable
private fun Field(label: String, value: String, type: KeyboardType = KeyboardType.Text, onChange: (String) -> Unit) {
    Text(label, style = S.small, modifier = Modifier.padding(top = 14.dp, bottom = 4.dp))
    BasicTextField(
        value = value, onValueChange = onChange, singleLine = true, textStyle = S.body,
        keyboardOptions = KeyboardOptions(keyboardType = type), cursorBrush = SolidColor(S.bone),
        modifier = Modifier.fillMaxWidth().background(S.surf, RoundedCornerShape(3.dp)).border(1.dp, S.rule, RoundedCornerShape(3.dp)).padding(12.dp),
    )
}
