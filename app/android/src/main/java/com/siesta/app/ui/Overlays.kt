package com.siesta.app.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.siesta.app.AppViewModel
import com.siesta.app.Overlay

@Composable
fun OverlayHost(vm: AppViewModel, o: Overlay) {
    when (o) {
        is Overlay.Alert -> AlertOverlay(vm, o)
        is Overlay.Break -> BreakOverlay(vm, o)
        is Overlay.Collapse -> CollapseOverlay(vm, o)
        is Overlay.Calling -> CallingOverlay(vm, o)
    }
}

@Composable
private fun Full(bg: Color, content: @Composable ColumnScope.() -> Unit) =
    Column(Modifier.fillMaxSize().background(bg).padding(horizontal = 24.dp, vertical = 36.dp)) { content() }

@Composable
private fun Kv(k: String, v: String) = Row(Modifier.fillMaxWidth().padding(vertical = 5.dp)) {
    Text(k, style = S.body.copy(color = S.bone.copy(alpha = .8f)), modifier = Modifier.weight(1f))
    Text(v, style = S.h2)
}

@Composable
private fun AlertOverlay(vm: AppViewModel, o: Overlay.Alert) = Full(S.c3) {
    Text("SIESTA · NOW · BAND BUZZING RED", style = S.label.copy(color = Color(0xFFFFD9C9)))
    Spacer(Modifier.height(10.dp))
    Text("Take a shade break", style = S.h1.copy(fontSize = 46.sp, lineHeight = 46.sp))
    Spacer(Modifier.height(12.dp))
    Text(o.reason + ".", style = S.body.copy(fontSize = 17.sp))
    Spacer(Modifier.height(20.dp))
    o.core?.let { Kv("Core temp, est.", "%.2f °C".format(it)) }
    o.hr?.let { Kv("Heart rate", "${it.toInt()} bpm") }
    o.psi?.let { Kv("Strain index", "%.1f / 10".format(it)) }
    Spacer(Modifier.weight(1f))
    Btn("Start break", Modifier.fillMaxWidth()) { vm.startBreak() }
    Spacer(Modifier.height(10.dp))
    GhostBtn("Ignore for now", Modifier.fillMaxWidth()) { vm.ignoreAlert() }
}

@Composable
private fun BreakOverlay(vm: AppViewModel, o: Overlay.Break) = Full(S.abg) {
    val hr = o.hrs.lastOrNull()
    Text("ON BREAK · ${o.hrs.size} MIN", style = S.label.copy(color = S.shade))
    Spacer(Modifier.height(10.dp))
    Text(if (o.cleared) "Cleared to go back" else "Not cleared yet", style = S.h1.copy(fontSize = 44.sp, lineHeight = 44.sp, color = if (o.cleared) S.shade else S.bone))
    Text(if (o.cleared) "Heart rate has recovered under 110. Band glowing green." else "Stay in the shade until heart rate drops under 110.", style = S.body.copy(color = S.ash))
    Spacer(Modifier.height(20.dp))
    Text(hr?.let { "${it.toInt()}" } ?: "–", style = S.big)
    Text("bpm", style = S.small)
    Spacer(Modifier.height(10.dp))
    RecoveryCurve(o.hrs)
    if (vm.live.source == "replay") Text("Replay: recovery curve from the real ride-3 break.", style = S.small)
    Spacer(Modifier.weight(1f))
    if (o.cleared) Btn("Back to work", Modifier.fillMaxWidth(), bg = S.shade, fg = Color(0xFF0B1414)) { vm.backToWork() }
    else Btn("Waiting…", Modifier.fillMaxWidth(), enabled = false) {}
}

@Composable
private fun CollapseOverlay(vm: AppViewModel, o: Overlay.Collapse) = Full(S.abg) {
    Text("POSSIBLE COLLAPSE DETECTED", style = S.label.copy(color = Color(0xFFFF8A66)))
    Spacer(Modifier.height(10.dp))
    Text("Are you OK?", style = S.h1.copy(fontSize = 46.sp, lineHeight = 46.sp))
    Text("Your phone felt a hard impact, then no movement.", style = S.body.copy(color = S.ash))
    Spacer(Modifier.weight(1f))
    Text("${o.secondsLeft}", style = S.big.copy(fontSize = 140.sp, lineHeight = 130.sp), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
    Text("seconds until Siesta calls ${vm.contact}", style = S.body.copy(color = S.ash), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
    Spacer(Modifier.weight(1f))
    Btn("I'm OK", Modifier.fillMaxWidth()) { vm.imOk() }
    Spacer(Modifier.height(10.dp))
    GhostBtn("Call now", Modifier.fillMaxWidth()) { vm.skipCountdown() }
}

@Composable
private fun CallingOverlay(vm: AppViewModel, o: Overlay.Calling) = Full(S.abg) {
    Text(
        if (o.simulated) "SIESTA EMERGENCY CALL · SIMULATED (TWILIO NOT CONFIGURED)" else "SIESTA EMERGENCY CALL · ${o.status.uppercase()}",
        style = S.label, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth(),
    )
    Spacer(Modifier.height(40.dp))
    Text("Calling ${vm.contact}", style = S.h1.copy(fontSize = 40.sp, lineHeight = 40.sp), textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
    Spacer(Modifier.height(24.dp))
    Text("AUTOMATED MESSAGE", style = S.label)
    Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Spacer(Modifier.width(3.dp).height(80.dp).background(S.c2))
        Text("“${o.message}”", style = S.body)
    }
    Spacer(Modifier.weight(1f))
    Btn("End call", Modifier.fillMaxWidth()) { vm.endCall() }
}
