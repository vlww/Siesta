package com.siesta.app.sensors

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Possible collapse = a hard impact (> ~3 g) followed by ~5 s of stillness, from the PHONE's accelerometer
 * (the Sensor Bio SDK has no accelerometer stream).
 */
class CollapseDetector(context: Context, private val onCollapse: () -> Unit) : SensorEventListener {
    private val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var impactAt = 0L
    private var lastMotionAt = 0L
    private var fired = false

    fun start() {
        sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_GAME) }
    }

    fun stop() = sm.unregisterListener(this)

    override fun onSensorChanged(e: SensorEvent) {
        val g = sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2]) / SensorManager.GRAVITY_EARTH
        val now = System.currentTimeMillis()
        if (g > IMPACT_G) { impactAt = now; lastMotionAt = now; fired = false; return }
        if (impactAt == 0L) return
        if (abs(g - 1f) > STILL_TOLERANCE_G) lastMotionAt = now
        // stillness must start within 2 s of the impact and last STILL_MS
        if (now - impactAt > STILL_MS + 4000 && now - lastMotionAt < STILL_MS) { impactAt = 0L; return }
        if (!fired && now - lastMotionAt >= STILL_MS && now - impactAt >= STILL_MS) {
            fired = true
            impactAt = 0L
            onCollapse()
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    companion object {
        const val IMPACT_G = 3.0f
        const val STILL_MS = 5000L
        const val STILL_TOLERANCE_G = 0.15f
    }
}
