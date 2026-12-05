package com.siesta.app

import android.app.Application
import com.siesta.app.band.SensorBioBandSource

class SiestaApp : Application() {
    override fun onCreate() {
        super.onCreate()
        SensorBioBandSource.initialize(this)   // no-op in Replay-only builds
    }
}
