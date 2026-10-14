package dev.glassp.ha_sidecar

/**
 * The two rules that keep a locked kiosk locked, without Android types so they can be unit tested.
 *
 *  1. The sidecar's own package is always allowed to be in front (the PIN pad, alarm and idle screen are its pages), so the
 *     allowlist alone does not keep its *management* screens away. While the kiosk is locked the main page is therefore never
 *     shown: [effectiveRoute] turns it into the PIN pad.
 *  2. If the companion app dies or is killed (a WebView update does that) the sidecar or the launcher is left in front.
 *     [dashboardMissing] says when that is the case and [AwayTracker] turns it into one relaunch after a short grace period.
 */
object LockPolicy {
    private const val SYSTEM_UI = "com.android.systemui"

    /** How long the dashboard may be absent before it is started again, and how often that is retried while it stays absent. */
    const val AWAY_GRACE_MS = 15_000L
    const val RETRY_MS = 20_000L

    /** A locked kiosk shows the PIN pad where the main page was asked for. Every other page is unchanged. */
    fun effectiveRoute(requested: String, locked: Boolean): String =
        if (locked && requested == UiHost.MAIN) UiHost.PIN else requested

    /**
     * True when the kiosk is locked, nothing legitimate is on screen ([busy]: alarm, timer, PIN pad, idle screen, voice, system
     * update) and what is in front is neither the companion app, the lock screen nor an app the user allowed ([allowedOthers]).
     * [front] null = unknown, which is never reported as missing.
     */
    fun dashboardMissing(locked: Boolean, busy: Boolean, front: String?, target: String, allowedOthers: Set<String>): Boolean =
        locked && !busy && front != null && front != target && front != SYSTEM_UI && front !in allowedOthers

    /** Turns "missing right now" observations into "start it again now": after [AWAY_GRACE_MS], then every [RETRY_MS]. */
    class AwayTracker(private val graceMs: Long = AWAY_GRACE_MS, private val retryMs: Long = RETRY_MS) {
        private var since = -1L
        private var lastFire = -1L

        /** @param now a monotonic clock in ms. @return true when the dashboard should be started now. */
        fun observe(missing: Boolean, now: Long): Boolean {
            if (!missing) {
                since = -1L
                lastFire = -1L
                return false
            }
            if (since < 0) since = now
            if (now - since < graceMs) return false
            if (lastFire >= 0 && now - lastFire < retryMs) return false
            lastFire = now
            return true
        }
    }
}
