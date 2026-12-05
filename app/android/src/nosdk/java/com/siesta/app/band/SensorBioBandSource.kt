package com.siesta.app.band

import android.app.Application
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.emptyFlow

/**
 * DOCUMENTED STUB, used only for builds with -Psiesta.useSensorBioSdk=false (when the Sensor Bio SDK
 * package can't be fetched). Same API as the real implementation in src/sdk; every call reports
 * "unavailable" so the app runs on ReplayBandSource.
 */
class SensorBioBandSource : BandSource {
    override val label = "Sensor Bio band (SDK not in this build)"
    override val isReplay = false
    override val state: StateFlow<BandState> = MutableStateFlow(BandState.Error("Sensor Bio SDK not included in this build"))
    val pairing: StateFlow<PairingUi> = MutableStateFlow(PairingUi("unavailable", message = "SDK not included in this build"))
    suspend fun signIn(organizationId: String, sdkToken: String, userId: String): Result<Unit> =
        Result.failure(IllegalStateException("SDK not included in this build"))
    fun beginPairing() = Result.failure<Unit>(IllegalStateException("SDK not included"))
    fun selectDevice(mac: String) = Result.failure<Unit>(IllegalStateException("SDK not included"))
    fun endPairing() = Result.failure<Unit>(IllegalStateException("SDK not included"))
    override fun readings(): Flow<Reading> = emptyFlow()
    override suspend fun start() {}
    override suspend fun stop() {}
    override suspend fun signalAlert() {}
    override suspend fun signalCleared() {}

    companion object {
        const val AVAILABLE = false
        fun initialize(app: Application) {}
    }
}
