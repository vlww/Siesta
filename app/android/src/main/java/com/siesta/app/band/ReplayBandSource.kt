package com.siesta.app.band

import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flow

/**
 * Replays a real recorded gym ride, one minute per [msPerMinute]. Rides come from the backend
 * (GET /api/rides, i.e. data/rides_minute.json); if the backend can't be reached, the two-hoodie ride's
 * heart rate is built in so the demo still runs. Always labelled "Replay" in the UI.
 */
class ReplayBandSource(
    private val rides: Map<String, List<Double>>,
    val ride: String = "S2",
    private val msPerMinute: Long = 1500,
) : BandSource {
    override val label = "Replay · ${RIDE_NAMES[ride] ?: ride} ride"
    override val isReplay = true
    private val _state = MutableStateFlow<BandState>(BandState.Ready("Recorded ride $ride"))
    override val state: StateFlow<BandState> = _state

    private enum class Mode { RIDE, HOLD, RECOVERY, DONE }
    private val mode = MutableStateFlow(Mode.RIDE)
    var lastSignal: String? = null
        private set

    override fun readings(): Flow<Reading> = flow {
        val hrs = rides[ride] ?: rides.getValue("S2")
        var minute = 0.0
        var i = 0
        mode.value = Mode.RIDE
        while (i < hrs.size) {
            when (mode.value) {
                Mode.HOLD -> { mode.first { it != Mode.HOLD }; continue }
                Mode.RECOVERY -> {
                    for (h in RECOVERY) {
                        if (mode.value != Mode.RECOVERY) break
                        minute += 1
                        emit(Reading(System.currentTimeMillis() / 1000, h, minute = minute))
                        delay(msPerMinute)
                    }
                    if (mode.value == Mode.RECOVERY) mode.value = Mode.HOLD   // wait for "back to work"
                    continue
                }
                Mode.DONE -> return@flow
                Mode.RIDE -> {
                    emit(Reading(System.currentTimeMillis() / 1000, hrs[i], minute = minute))
                    i += 1
                    minute += 1
                    delay(msPerMinute)
                }
            }
        }
    }

    override suspend fun start() { mode.value = Mode.RIDE }
    override suspend fun stop() { mode.value = Mode.DONE }
    override suspend fun signalAlert() { lastSignal = "alert"; mode.value = Mode.HOLD }
    override suspend fun signalCleared() { lastSignal = "cleared" }
    override fun onBreakStarted() { mode.value = Mode.RECOVERY }
    override fun onResume() { mode.value = Mode.RIDE }

    companion object {
        val RIDE_NAMES = mapOf("S2" to "Two hoodies", "S3" to "Hoodies + breaks", "S1b" to "T-shirt")
        /** Ride 3 break: heart rate by minute after stopping (real data). */
        val RECOVERY = listOf(155.0, 132.0, 110.0, 99.0)
        /** Two-hoodie ride heart rate by minute (copy of data/rides_minute.json S2), the offline fallback. */
        val S2_HR = listOf(125.5, 129.0, 137.5, 141.0, 149.0, 144.0, 144.0, 150.0, 146.0, 149.0, 155.0, 158.0,
            156.5, 150.0, 151.0, 150.0, 154.0, 158.0, 158.0, 163.0, 155.0, 157.0, 164.0, 164.5, 164.0, 168.0,
            166.0, 164.0, 162.0, 159.5, 163.0)
    }
}
