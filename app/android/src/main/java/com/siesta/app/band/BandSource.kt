package com.siesta.app.band

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow

/** One heart-rate reading. [minute] != null means it is already a 1-minute aggregate (replay). */
data class Reading(
    val epochSec: Long,
    val hr: Double,
    val hrv: Double? = null,
    val rr: Double? = null,
    val minute: Double? = null,
)

sealed interface BandState {
    data object Idle : BandState
    data class Busy(val message: String) : BandState
    data class Ready(val name: String, val battery: Int? = null, val worn: Boolean? = null) : BandState
    data class Error(val message: String) : BandState
}

data class PairingUi(
    val phase: String = "idle",              // idle | scanning | connecting | confirm | paired | failed | unavailable
    val devices: List<Pair<String, String>> = emptyList(),   // (macAddress, name)
    val message: String = "",
)

/**
 * Everything the app needs from a band. Two implementations:
 *  - [ReplayBandSource]: plays the recorded gym rides (rides_minute.json, served by the backend).
 *  - [SensorBioBandSource]: the real Sensor Bio SDK (live HR stream, haptic motor, user LED).
 */
interface BandSource {
    val label: String
    val isReplay: Boolean
    val state: StateFlow<BandState>
    /** Cold stream of readings while the shift runs. */
    fun readings(): Flow<Reading>
    suspend fun start()
    suspend fun stop()
    /** Break alert: buzz the wrist and glow red. */
    suspend fun signalAlert()
    /** Cleared to go back: glow green. */
    suspend fun signalCleared()
    /** The wearer started a shade break (replay switches to the recorded recovery). */
    fun onBreakStarted() {}
    /** The wearer went back to work (or ignored the alert): continue. */
    fun onResume() {}
}
