package com.siesta.app

import android.app.Application
import android.content.Context
import android.os.VibrationEffect
import android.os.VibratorManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.siesta.app.band.BandSource
import com.siesta.app.band.ReplayBandSource
import com.siesta.app.band.SensorBioBandSource
import com.siesta.app.net.Backend
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

enum class Tab { Today, Live, Crew, You }

sealed interface Overlay {
    data class Alert(val reason: String, val core: Double?, val hr: Double?, val psi: Double?) : Overlay
    data class Break(val hrs: List<Double>, val cleared: Boolean) : Overlay
    data class Collapse(val secondsLeft: Int) : Overlay
    data class Calling(val message: String, val simulated: Boolean, val status: String) : Overlay
}

data class LiveUi(
    val status: String = "idle", val source: String = "none", val minute: Double? = null, val hr: Double? = null,
    val core: Double? = null, val psi: Double? = null, val psiBand: String? = null, val eta: Double? = null,
    val hrLimit: Int = 160, val path: List<Triple<Double, Double, Double>> = emptyList(),   // (minute, core, hr)
    val breakHr: List<Double> = emptyList(), val reason: String? = null,
)

class AppViewModel(app: Application) : AndroidViewModel(app) {
    private val prefs = app.getSharedPreferences("siesta", Context.MODE_PRIVATE)

    // settings (You screen)
    var backendUrl by mutableStateOf(prefs.getString("backend", BuildConfig.BACKEND_URL)!!)
    var age by mutableStateOf(prefs.getInt("age", 20))
    var contact by mutableStateOf(prefs.getString("contact", "Mom")!!)
    var buddy by mutableStateOf(prefs.getString("buddy", "Wearer 9")!!)
    var useBand by mutableStateOf(prefs.getBoolean("useBand", false))
    var ride by mutableStateOf("S2")

    // data
    var tab by mutableStateOf(Tab.Today)
    var me by mutableStateOf<JSONObject?>(null)
    var crew by mutableStateOf<JSONObject?>(null)
    var heatIndex by mutableStateOf(104)
    var heatLabel by mutableStateOf("Preview: typical July afternoon in Austin (not a forecast)")
    var error by mutableStateOf<String?>(null)

    // live
    var live by mutableStateOf(LiveUi())
    var shiftRunning by mutableStateOf(false)
    var connected by mutableStateOf(false)
    var overlay by mutableStateOf<Overlay?>(null)
    var bandLabel by mutableStateOf("Replay")
    var bandStatus by mutableStateOf("")

    val sensorBio: SensorBioBandSource by lazy { SensorBioBandSource() }
    private var backend = Backend(backendUrl)
    private var socket: Backend.Live? = null
    private var band: BandSource? = null
    private var shiftJob: Job? = null
    private var countdownJob: Job? = null

    init { refresh() }

    fun saveSettings() {
        prefs.edit().putString("backend", backendUrl).putInt("age", age).putString("contact", contact)
            .putString("buddy", buddy).putBoolean("useBand", useBand).apply()
        backend = Backend(backendUrl)
        refresh()
    }

    fun refresh() = viewModelScope.launch {
        runCatching {
            me = backend.me(heatIndex)
            crew = backend.crew()
            error = null
        }.onFailure { error = "Can't reach the Siesta backend at $backendUrl (${it.message})" }
    }

    fun setHeat(hi: Int, label: String = "Heat index set by hand (sample)") {
        heatIndex = hi; heatLabel = label
        viewModelScope.launch { runCatching { me = backend.me(hi) } }
    }

    fun useHeatSource(preview: Boolean) = viewModelScope.launch {
        runCatching {
            val h = backend.heat(preview)
            setHeat(Math.round(h.getDouble("heat_index_f")).toInt(), h.optString("label"))
        }.onFailure { error = "Heat index unavailable (${it.message})" }
    }

    // ------------------------------------------------------------------ shift
    fun startShift() {
        if (shiftRunning) return
        shiftRunning = true
        tab = Tab.Live
        shiftJob = viewModelScope.launch {
            val source: BandSource = if (useBand && SensorBioBandSource.AVAILABLE) sensorBio else {
                val rides = runCatching { backend.rides() }.getOrElse { mapOf("S2" to ReplayBandSource.S2_HR) }
                ReplayBandSource(rides, if (rides.containsKey(ride)) ride else "S2")
            }
            band = source
            bandLabel = source.label
            source.state.onEach { bandStatus = it.toString() }.launchIn(this)
            val ws = backend.Live(if (source.isReplay) "replay" else "band")
            socket = ws
            ws.connected.onEach { connected = it }.launchIn(this)
            ws.messages.onEach { onServer(it) }.launchIn(this)
            // wait (briefly) for the socket before publishing
            repeat(30) { if (!ws.connected.value) delay(100) }
            ws.send(JSONObject().put("type", "profile").put("age", age))
            ws.send(JSONObject().put("type", "start").put("ride", if (source.isReplay) ride else null))
            source.start()
            source.readings().collect { r ->
                val o = JSONObject().put("t", r.epochSec).put("hr", r.hr)
                r.hrv?.let { o.put("hrv", it) }
                r.rr?.let { o.put("rr", it) }
                r.minute?.let { o.put("minute", it).put("agg", "min") }
                ws.send(o)
            }
        }
    }

    fun stopShift() {
        viewModelScope.launch { band?.stop() }
        socket?.send(JSONObject().put("type", "stop"))
        shiftJob?.cancel()
        socket?.close()
        socket = null
        shiftRunning = false
        overlay = null
    }

    private fun onServer(m: JSONObject) {
        when {
            m.optString("cmd") == "alert" -> {
                // the alert carries the readings of the minute that fired it (state for that minute follows)
                fun d(k: String) = if (m.has(k) && !m.isNull(k)) m.optDouble(k) else null
                overlay = Overlay.Alert(m.optString("reason"), d("core_est") ?: live.core, d("hr") ?: live.hr, d("psi") ?: live.psi)
                vibrate()
                viewModelScope.launch { band?.signalAlert() }
            }
            m.optString("cmd") == "cleared" -> {
                viewModelScope.launch { band?.signalCleared() }
                val o = overlay
                overlay = Overlay.Break(if (o is Overlay.Break) o.hrs + m.optDouble("hr") else listOf(m.optDouble("hr")), true)
            }
            m.optString("type") == "state" -> {
                live = parseState(m)
                val o = overlay
                if (o is Overlay.Break && !o.cleared) overlay = Overlay.Break(live.breakHr, false)
            }
        }
    }

    private fun parseState(m: JSONObject): LiveUi {
        val p = m.optJSONArray("path") ?: JSONArray()
        val path = (0 until p.length()).map { i -> p.getJSONArray(i).let { Triple(it.getDouble(0), it.getDouble(1), it.getDouble(2)) } }
        val b = m.optJSONArray("break_hr") ?: JSONArray()
        fun d(k: String) = if (m.isNull(k)) null else m.optDouble(k)
        return LiveUi(
            status = m.optString("status"), source = m.optString("source"), minute = d("minute"), hr = d("hr"),
            core = d("core_est"), psi = d("psi"), psiBand = m.optString("psi_band").takeIf { it.isNotEmpty() && it != "null" },
            eta = d("eta_38_min"), hrLimit = m.optInt("hr_limit", 180 - age), path = path,
            breakHr = (0 until b.length()).map { b.getDouble(it) }, reason = m.optString("reason").takeIf { it != "null" },
        )
    }

    fun startBreak() {
        socket?.send(JSONObject().put("type", "break"))
        band?.onBreakStarted()
        overlay = Overlay.Break(emptyList(), false)
    }

    fun ignoreAlert() {
        socket?.send(JSONObject().put("type", "ignore"))
        band?.onResume()
        overlay = null
    }

    fun backToWork() {
        band?.onResume()
        overlay = null
    }

    // ------------------------------------------------------------------ collapse → call
    fun onCollapse() {
        if (overlay is Overlay.Collapse || overlay is Overlay.Calling) return
        socket?.send(JSONObject().put("type", "collapse"))
        vibrate()
        countdownJob?.cancel()
        countdownJob = viewModelScope.launch {
            for (s in 30 downTo 1) { overlay = Overlay.Collapse(s); delay(1000) }
            callForHelp()
        }
    }

    fun imOk() { countdownJob?.cancel(); overlay = null }
    fun skipCountdown() { countdownJob?.cancel(); viewModelScope.launch { callForHelp() } }

    private suspend fun callForHelp() {
        val l = live
        val body = JSONObject().put("reason", "Possible collapse: impact then no movement")
            .put("contact_name", contact).put("buddy", buddy).put("location", "Hackathon venue, Austin")
        l.core?.let { body.put("core_est", it) }
        l.hr?.let { body.put("hr", it) }
        overlay = Overlay.Calling("Calling $contact…", simulated = true, status = "dialing")
        val r = runCatching { backend.emergency(body) }
        overlay = r.fold(
            { Overlay.Calling(it.optString("message"), it.optBoolean("simulated", true), it.optString("status")) },
            { Overlay.Calling("Couldn't reach the backend to place the call (${it.message}). Call 911.", true, "failed") },
        )
    }

    fun endCall() { overlay = null }

    // ------------------------------------------------------------------ Sensor Bio sign-in
    fun signInBand() = viewModelScope.launch {
        runCatching {
            val t = backend.sdkToken()
            sensorBio.signIn(t.getString("organization_id"), t.getString("sdk_token"), t.optString("user_id")).getOrThrow()
        }.onFailure { bandStatus = "Sign-in failed: ${it.message}" }
    }

    private fun vibrate() {
        runCatching {
            val vm = getApplication<Application>().getSystemService(VibratorManager::class.java)
            vm.defaultVibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 400, 150, 400, 150, 600), -1))
        }
    }

    override fun onCleared() { socket?.close() }
}
