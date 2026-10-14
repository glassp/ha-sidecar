package dev.glassp.ha_sidecar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LockPolicyTest {
    @Test fun lockedMainPageBecomesThePinPad() {
        assertEquals(UiHost.PIN, LockPolicy.effectiveRoute(UiHost.MAIN, locked = true))
    }

    @Test fun unlockedMainPageIsShown() {
        assertEquals(UiHost.MAIN, LockPolicy.effectiveRoute(UiHost.MAIN, locked = false))
    }

    @Test fun otherPagesAreNeverChanged() {
        for (r in listOf(UiHost.PIN, UiHost.ALARM, UiHost.GLANCE, UiHost.VOICE)) {
            assertEquals(r, LockPolicy.effectiveRoute(r, locked = true))
            assertEquals(r, LockPolicy.effectiveRoute(r, locked = false))
        }
    }

    private val target = "io.homeassistant.companion.android"
    private val me = "dev.glassp.ha_sidecar"

    private fun missing(front: String?, locked: Boolean = true, busy: Boolean = false, others: Set<String> = emptySet()) =
        LockPolicy.dashboardMissing(locked, busy, front, target, others)

    @Test fun sidecarOrLauncherInFrontWhileLockedIsMissing() {
        assertTrue(missing(me))
        assertTrue(missing("com.sec.android.app.launcher"))
    }

    @Test fun companionInFrontIsFine() = assertFalse(missing(target))

    @Test fun unlockedBusyOrUnknownIsNeverMissing() {
        assertFalse(missing(me, locked = false))
        assertFalse("PIN pad, alarm, idle screen, update", missing(me, busy = true))
        assertFalse(missing(null))
    }

    @Test fun lockScreenAndAllowedAppsAreNotMissing() {
        assertFalse(missing("com.android.systemui"))
        assertFalse(missing("com.example.allowed", others = setOf("com.example.allowed")))
        assertTrue(missing("com.example.other", others = setOf("com.example.allowed")))
    }

    @Test fun relaunchOnlyAfterTheGracePeriod() {
        val t = LockPolicy.AwayTracker(graceMs = 15_000, retryMs = 20_000)
        assertFalse(t.observe(true, 1_000))
        assertFalse(t.observe(true, 10_000))
        assertTrue(t.observe(true, 16_000))
    }

    @Test fun retriesWhileItStaysAway() {
        val t = LockPolicy.AwayTracker(graceMs = 15_000, retryMs = 20_000)
        t.observe(true, 0)
        assertTrue(t.observe(true, 15_000))
        assertFalse(t.observe(true, 25_000))
        assertTrue(t.observe(true, 35_000))
    }

    @Test fun comingBackStartsTheGraceOver() {
        val t = LockPolicy.AwayTracker(graceMs = 15_000, retryMs = 20_000)
        t.observe(true, 0)
        assertTrue(t.observe(true, 15_000))
        assertFalse(t.observe(false, 16_000))
        assertFalse("a new absence gets the grace period again", t.observe(true, 17_000))
        assertTrue(t.observe(true, 32_000))
    }
}
