package dev.glassp.ha_sidecar

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/**
 * "Upcoming alarm" notification, like a stock clock app: from [LEAD_MS] before the next alarm a silent
 * notification names it (plus the ones after it that day) with two actions:
 *
 *  - *this alarm off*: every alarm at that minute (a managed alarm and its backup count as one) skips this
 *    ring: one-shots are switched off, repeating alarms skip their next occurrence;
 *  - *all today off*: the same for every alarm still due that day.
 *
 * Everything happens on the phone, so it works without a connection to Home Assistant; it is reported as
 * `alarm_skipped` (reason `upcoming`) per alarm and `alarms_skipped_today` for the whole day.
 * [refresh] runs after every change to an alarm (see [AlarmScheduler]) and keeps one check alarm armed; it also
 * purges managed alarms that are done ([Alarm.isDone]) and wakes up again when the next one will be.
 */
object UpcomingAlarm {
    const val LEAD_MS = 60 * 60_000L
    const val ACTION_CHECK = "dev.glassp.ha_sidecar.UPCOMING_CHECK"
    const val ACTION_SKIP_ONE = "dev.glassp.ha_sidecar.UPCOMING_SKIP_ONE"
    const val ACTION_SKIP_DAY = "dev.glassp.ha_sidecar.UPCOMING_SKIP_DAY"
    private const val CHANNEL = "upcoming_alarm"
    private const val NOTIFICATION_ID = 4712

    private fun de() = Locale.getDefault().language == "de"

    private fun broadcast(ctx: Context, action: String, extra: (Intent) -> Unit = {}): PendingIntent =
        PendingIntent.getBroadcast(
            ctx, action.hashCode(),
            Intent(ctx, UpcomingReceiver::class.java).setAction(action).also(extra),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** Alarms that will really ring next: enabled, not snoozed (that one already rang), not muted then. */
    private fun upcoming(ctx: Context, now: Long): List<Pair<Alarm, Long>> {
        val mutedUntil = Prefs.alarmsMutedUntil(ctx)
        return AlarmStore.all(ctx).mapNotNull { a ->
            if (a.snoozedUntil > now) return@mapNotNull null
            val at = a.nextTriggerMillis(now) ?: return@mapNotNull null
            if (at < mutedUntil) null else a to at
        }.sortedBy { it.second }
    }

    private fun minuteOf(ms: Long) = ms / 60_000L

    private fun dayOf(ms: Long): LocalDate = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalDate()

    fun refresh(ctx: Context, now: Long = System.currentTimeMillis()) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val check = broadcast(ctx, ACTION_CHECK)
        am.cancel(check)
        AlarmScheduler.purgeDone(ctx, now)
        // wake again when the next managed alarm that is past becomes done, so it gets purged
        val purgeAt = nextPurge(ctx, now)
        val list = upcoming(ctx, now)
        val next = list.firstOrNull()
        if (next == null) {
            nm.cancel(NOTIFICATION_ID)
            purgeAt?.let { arm(am, it, check) }
            return
        }
        val at = next.second
        if (at - now > LEAD_MS) {
            nm.cancel(NOTIFICATION_ID)
            arm(am, minOf(at - LEAD_MS, purgeAt ?: Long.MAX_VALUE), check)
            return
        }
        show(ctx, list, at, now)
        // once it has rung, the following alarm may already be within the hour
        arm(am, minOf(at + 60_000L, purgeAt ?: Long.MAX_VALUE), check)
    }

    /** When the soonest managed dated one-shot that is not yet [Alarm.isDone] will be (null: none pending). */
    private fun nextPurge(ctx: Context, now: Long): Long? {
        val zone = ZoneId.systemDefault()
        return AlarmStore.all(ctx).mapNotNull { a ->
            if (a.managedBy.isBlank() || a.days.isNotEmpty()) return@mapNotNull null
            val on = a.date?.let { runCatching { LocalDate.parse(it) }.getOrNull() } ?: return@mapNotNull null
            val at = on.atTime(a.hour, a.minute).atZone(zone).toInstant().toEpochMilli()
            (at + Alarm.PURGE_AFTER_MS + 60_000L).takeIf { it > now }
        }.minOrNull()
    }

    private fun arm(am: AlarmManager, at: Long, op: PendingIntent) {
        try {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, op)
        } catch (_: SecurityException) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, op)
        }
    }

    private fun show(ctx: Context, list: List<Pair<Alarm, Long>>, at: Long, now: Long) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, if (de()) "Anstehende Wecker" else "Upcoming alarms", NotificationManager.IMPORTANCE_LOW)
        )
        val fmt = android.text.format.DateFormat.getTimeFormat(ctx)
        val time = { ms: Long -> fmt.format(java.util.Date(ms)) }
        val same = list.filter { minuteOf(it.second) == minuteOf(at) }
        val label = same.map { it.first.label }.firstOrNull { it.isNotBlank() }.orEmpty()
        val later = list.filter { minuteOf(it.second) > minuteOf(at) && dayOf(it.second) == dayOf(at) }
            .map { time(it.second) }.distinct().take(4)
        val text = listOfNotNull(
            label.ifBlank { null },
            if (later.isEmpty()) null else (if (de()) "danach " else "then ") + later.joinToString(", "),
        ).joinToString(" · ")
        fun action(title: String, act: String, extra: (Intent) -> Unit) = Notification.Action.Builder(
            Icon.createWithResource(ctx, android.R.drawable.ic_lock_idle_alarm), title, broadcast(ctx, act, extra),
        ).build()
        val open = PendingIntent.getActivity(
            ctx, 0, Intent(ctx, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle((if (de()) "Wecker um " else "Alarm at ") + time(at))
            .apply { if (text.isNotEmpty()) setContentText(text) }
            .setCategory(Notification.CATEGORY_REMINDER)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(open)
            .setTimeoutAfter((at - now).coerceAtLeast(1_000L))
            .addAction(action(if (de()) "Diesen Wecker aus" else "Turn this one off", ACTION_SKIP_ONE) {
                it.putExtra("at", at)
            })
            .apply {
                if (later.isNotEmpty()) {
                    addAction(action(if (de()) "Alle heute aus" else "All today off", ACTION_SKIP_DAY) {
                        it.putExtra("at", at)
                    })
                }
            }
            .build()
        nm.notify(NOTIFICATION_ID, n)
    }

    /** Every alarm ringing at the minute of [at] skips that ring. */
    fun skipOne(ctx: Context, at: Long, now: Long = System.currentTimeMillis()) {
        upcoming(ctx, now).filter { minuteOf(it.second) == minuteOf(at) }
            .forEach { AlarmEngine.skipOccurrence(ctx, it.first, "upcoming") }
        refresh(ctx)
    }

    /** Every alarm still due on the day of [at] skips its ring that day. */
    fun skipDay(ctx: Context, at: Long, now: Long = System.currentTimeMillis()) {
        val day = dayOf(at)
        val hit = upcoming(ctx, now).filter { dayOf(it.second) == day }.map { it.first }
        hit.forEach { AlarmEngine.skipOccurrence(ctx, it, "upcoming") }
        if (hit.isNotEmpty()) {
            val managed = hit.firstOrNull { it.managedBy.isNotBlank() }
            EventBus.emit(
                "alarms_skipped_today",
                mapOf("ids" to hit.map { it.id }, "managed_by" to managed?.managedBy, "by" to (managed ?: hit.first()).id),
            )
        }
        refresh(ctx)
    }
}

/** Not exported: only our own PendingIntents reach it. */
class UpcomingReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val at = intent.getLongExtra("at", 0L)
        when (intent.action) {
            UpcomingAlarm.ACTION_CHECK -> UpcomingAlarm.refresh(context)
            UpcomingAlarm.ACTION_SKIP_ONE -> if (at > 0) UpcomingAlarm.skipOne(context, at)
            UpcomingAlarm.ACTION_SKIP_DAY -> if (at > 0) UpcomingAlarm.skipDay(context, at)
        }
    }
}
