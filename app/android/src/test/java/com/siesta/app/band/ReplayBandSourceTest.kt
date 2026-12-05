package com.siesta.app.band

import kotlinx.coroutines.flow.take
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReplayBandSourceTest {
    private val rides = mapOf("S2" to ReplayBandSource.S2_HR)

    @Test
    fun playsTheRideMinuteByMinute() = runTest {
        val src = ReplayBandSource(rides, "S2", msPerMinute = 1000)
        val out = src.readings().take(31).toList()
        assertEquals(31, out.size)
        assertEquals(ReplayBandSource.S2_HR, out.map { it.hr })
        assertEquals((0..30).map { it.toDouble() }, out.map { it.minute })
        assertTrue(src.label.startsWith("Replay"))
        assertTrue(src.isReplay)
    }

    @Test
    fun holdsOnAlertThenPlaysRecoveryOnBreakThenResumes() = runTest {
        val src = ReplayBandSource(rides, "S2", msPerMinute = 1000)
        val got = mutableListOf<Reading>()
        val job = launch { src.readings().collect { got += it } }
        advanceTimeBy(22_500)                 // minutes 0..22 emitted
        assertEquals(23, got.size)
        src.signalAlert()                     // server sent {"cmd":"alert"}
        advanceTimeBy(10_000)
        assertEquals("held while the alert is up", 23, got.size)
        src.onBreakStarted()                  // wearer tapped "Start break"
        advanceTimeBy(4_500)
        assertEquals(ReplayBandSource.RECOVERY, got.drop(23).map { it.hr })
        src.signalCleared()
        assertEquals("cleared", src.lastSignal)
        src.onResume()                        // "Back to work"
        advanceTimeBy(1_500)
        assertEquals("resumes the ride where it held", ReplayBandSource.S2_HR[23], got[23 + ReplayBandSource.RECOVERY.size].hr, 0.0)
        job.cancel()
    }
}
