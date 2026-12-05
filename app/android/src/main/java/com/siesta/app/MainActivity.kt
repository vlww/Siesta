package com.siesta.app

import android.Manifest
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.siesta.app.sensors.CollapseDetector
import com.siesta.app.ui.CrewScreen
import com.siesta.app.ui.LiveScreen
import com.siesta.app.ui.Logo
import com.siesta.app.ui.OverlayHost
import com.siesta.app.ui.Rule
import com.siesta.app.ui.S
import com.siesta.app.ui.TodayScreen
import com.siesta.app.ui.YouScreen

class MainActivity : ComponentActivity() {
    private val vm: AppViewModel by viewModels()
    private lateinit var collapse: CollapseDetector
    private var afterPermission: (() -> Unit)? = null
    private val btPermissions = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { res ->
        if (res.values.all { it }) afterPermission?.invoke()
        afterPermission = null
    }

    private fun requestBluetooth(then: () -> Unit) {
        afterPermission = then
        btPermissions.launch(
            if (Build.VERSION.SDK_INT >= 31) arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
            else arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),
        )
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        collapse = CollapseDetector(this) { runOnUiThread { vm.onCollapse() } }
        setContent { App(vm, ::requestBluetooth) }
    }

    override fun onResume() { super.onResume(); collapse.start() }
    override fun onPause() { super.onPause(); collapse.stop() }
}

@Composable
fun App(vm: AppViewModel, requestBluetooth: (() -> Unit) -> Unit) {
    Box(Modifier.fillMaxSize().background(S.abg)) {
        Column(Modifier.fillMaxSize()) {
            Row(Modifier.fillMaxWidth().background(S.brand).statusBarsPadding().padding(horizontal = 20.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Logo(26.dp)
            }
            Box(Modifier.weight(1f)) {
                when (vm.tab) {
                    Tab.Today -> TodayScreen(vm)
                    Tab.Live -> LiveScreen(vm)
                    Tab.Crew -> CrewScreen(vm)
                    Tab.You -> YouScreen(vm, requestBluetooth)
                }
            }
            Rule()
            Row(Modifier.fillMaxWidth().background(S.abg).navigationBarsPadding().height(58.dp)) {
                Tab.entries.forEach { t ->
                    val on = vm.tab == t
                    Box(Modifier.weight(1f).fillMaxSize().clickable { vm.tab = t; if (t == Tab.Crew || t == Tab.Today) vm.refresh() },
                        contentAlignment = Alignment.Center) {
                        Text(t.name, color = if (on) S.bone else S.ash, fontSize = 15.sp, fontWeight = if (on) FontWeight.Bold else FontWeight.Normal)
                    }
                }
            }
        }
        vm.overlay?.let { Box(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().background(S.abg)) { OverlayHost(vm, it) } }
    }
}
