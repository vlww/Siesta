package com.siesta.app.band

import android.app.Application
import android.util.Log
import com.sensorbio.sensorbiosdk.SensorBioSDK
import com.sensorbio.sensorbiosdk.datatypes.SB_AppConfig
import com.sensorbio.sensorbiosdk.datatypes.SB_Environment
import com.sensorbio.sensorbiosdk.datatypes.SB_PairingState
import com.sensorbio.sensorbiosdk.datatypes.SB_RegisterUserOutcome
import com.sensorbio.sensorbiosdk.datatypes.SB_SDKCredentials
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.launchIn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.merge
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.launch

/** The real band, through the Sensor Bio Android SDK (com.sensorbio:sensorbio-sdk). */
class SensorBioBandSource : BandSource {
    override val label = "Sensor Bio band"
    override val isReplay = false
    private val _state = MutableStateFlow<BandState>(BandState.Idle)
    override val state: StateFlow<BandState> = _state
    private val _pairing = MutableStateFlow(PairingUi())
    val pairing: StateFlow<PairingUi> = _pairing
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var lastHrv: Double? = null
    private var lastRr: Double? = null

    init {
        if (SensorBioSDK.isInitialized) {
            combine(SensorBioSDK.connected, SensorBioSDK.batteryLevel, SensorBioSDK.worn) { c, b, w -> Triple(c, b, w) }
                .onEach { (c, b, w) ->
                    _state.value = if (c == true) BandState.Ready("Sensor Bio band", b, w)
                    else if (_state.value is BandState.Ready) BandState.Busy("Band disconnected") else _state.value
                }.launchIn(scope)
            SensorBioSDK.pairingState.onEach { s -> _pairing.value = s.toUi() }.launchIn(scope)
            SensorBioSDK.hrv.onEach { lastHrv = it.rmssdMs.toDouble().takeIf { v -> v > 0 } }.launchIn(scope)
            SensorBioSDK.rr.onEach { lastRr = it.bpm.toDouble().takeIf { v -> v > 0 } }.launchIn(scope)
        } else {
            _state.value = BandState.Error("Sensor Bio SDK not initialized")
        }
    }

    private fun SB_PairingState?.toUi(): PairingUi = when (this) {
        null -> PairingUi()
        is SB_PairingState.Scanning -> PairingUi("scanning", devices.map { it.macAddress to (it.name ?: "Sensor Bio band") }, "Looking for bands…")
        is SB_PairingState.Connecting -> PairingUi("connecting", message = "Connecting to ${device.name}…")
        is SB_PairingState.AwaitingConfirmation -> PairingUi("confirm", message = "Press the button on the band to confirm")
        is SB_PairingState.Paired -> PairingUi("paired", message = "Paired")
        is SB_PairingState.Failed -> PairingUi("failed", message = "Pairing failed: ${reason.name}")
        else -> PairingUi(message = toString())
    }

    /** Sign in with a single-use token minted by our backend (POST /api/sdk-token). */
    suspend fun signIn(organizationId: String, sdkToken: String, userId: String): Result<Unit> = runCatching {
        SensorBioSDK.sdkCredentials = SB_SDKCredentials(organizationId, sdkToken)
        _state.value = BandState.Busy("Signing in…")
        when (val out = SensorBioSDK.registerUser(userId = userId)) {
            is SB_RegisterUserOutcome.Success -> { _state.value = BandState.Busy("Signed in. Pair or connect the band."); Unit }
            is SB_RegisterUserOutcome.Failed -> error("Sign-in failed: ${out.code}")
            else -> error("Sign-in failed")
        }
    }.onFailure { _state.value = BandState.Error(it.message ?: "Sign-in failed") }

    fun beginPairing() = runCatching { SensorBioSDK.beginPairing() }
        .onFailure { _pairing.value = PairingUi("failed", message = it.message ?: "Bluetooth unavailable") }
    fun selectDevice(mac: String) = runCatching { SensorBioSDK.selectDevice(mac) }
    fun endPairing() = runCatching { SensorBioSDK.endPairing() }

    override fun readings(): Flow<Reading> = merge(
        SensorBioSDK.hr.filter { it.bpm > 0 }.map { Reading(it.epochSec.toLong(), it.bpm.toDouble(), lastHrv, lastRr) },
    )

    override suspend fun start() {}
    override suspend fun stop() {}

    override suspend fun signalAlert() {
        runCatching {
            SensorBioSDK.hapticMotor(pulse = true, intensity = 100, seconds = 3)
            SensorBioSDK.userLED(red = true, green = false, blue = false, blink = true, seconds = 30)
        }.onFailure { Log.w("Siesta", "band alert failed: ${it.message}") }
    }

    override suspend fun signalCleared() {
        runCatching {
            SensorBioSDK.hapticMotor(pulse = false, intensity = 40, seconds = 1)
            SensorBioSDK.userLED(red = false, green = true, blue = false, blink = false, seconds = 10)
        }.onFailure { Log.w("Siesta", "band cleared signal failed: ${it.message}") }
    }

    companion object {
        const val AVAILABLE = true
        fun initialize(app: Application) {
            runCatching {
                SensorBioSDK.initialize(app, SB_AppConfig("Siesta", false, SB_Environment.PRODUCTION))
            }.onFailure { Log.w("Siesta", "Sensor Bio SDK init failed: ${it.message}") }
        }
    }
}
