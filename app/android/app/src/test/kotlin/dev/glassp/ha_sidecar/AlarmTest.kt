package dev.glassp.ha_sidecar

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class AlarmTest {
    private val zone = ZoneId.systemDefault()
    private fun at(date: String, h: Int, m: Int) =
        LocalDate.parse(date).atTime(h, m).atZone(zone).toInstant().toEpochMilli()

    @Test fun datedOneShotRingsOnThatDayOnly() {
        val a = Alarm("a", 5, 5, date = "2026-11-30")
        // three days before: not the next 05:05, but the one on the 30th
        assertEquals(at("2026-11-30", 5, 5), a.nextTriggerMillis(at("2026-11-27", 19, 0)))
    }

    @Test fun datedOneShotWhoseMomentPassedNeverRings() {
        val a = Alarm("a", 5, 5, date = "2026-11-30")
        assertNull(a.nextTriggerMillis(at("2026-11-30", 5, 6)))
        assertNull(a.nextTriggerMillis(at("2026-12-01", 4, 0)))
    }

    @Test fun undatedOneShotKeepsRingingAtTheNextOccurrence() {
        val a = Alarm("a", 5, 5)
        assertEquals(at("2026-11-28", 5, 5), a.nextTriggerMillis(at("2026-11-27", 19, 0)))
    }

    @Test fun daysWinOverDate() {
        val a = Alarm("a", 7, 0, days = setOf(1), date = "2026-12-25") // Monday
        assertEquals(at("2026-11-30", 7, 0), a.nextTriggerMillis(at("2026-11-27", 19, 0)))
    }

    @Test fun snoozeOverridesTheDate() {
        val snoozed = at("2026-11-30", 5, 14)
        val a = Alarm("a", 5, 5, date = "2026-11-30", snoozedUntil = snoozed)
        assertEquals(snoozed, a.nextTriggerMillis(at("2026-11-30", 5, 6)))
    }

    @Test fun disabledNeverRings() {
        assertNull(Alarm("a", 5, 5, date = "2026-11-30", enabled = false).nextTriggerMillis(at("2026-11-27", 0, 0)))
    }

    @Test fun jsonKeepsDateManagerAndEdit() {
        val a = Alarm("a", 5, 5, date = "2026-11-30", managedBy = "sleep_tracker", editedAt = 42)
        assertEquals(a, Alarm.fromJson(a.toJson()))
        val plain = Alarm("b", 7, 0)
        val back = Alarm.fromJson(plain.toJson())
        assertNull(back.date)
        assertEquals("", back.managedBy)
        assertEquals(0L, back.editedAt)
    }

    @Test fun ringingKeepsTheFieldsWhenTheOneShotDisablesItself() {
        val a = Alarm("a", 5, 5, date = "2026-11-30", managedBy = "sleep_tracker")
        val after = a.copy(enabled = a.days.isNotEmpty(), snoozedUntil = 0, skipNext = false)
        assertEquals("2026-11-30", after.date)
        assertEquals("sleep_tracker", after.managedBy)
    }

    @Test fun managedDatedOneShotIsDoneAnHourAfterItsMoment() {
        val a = Alarm("a", 8, 0, date = "2026-12-03", managedBy = "sleep_assistant", enabled = false)
        assertFalse(a.isDone(at("2026-12-03", 8, 30)))
        assertTrue(a.isDone(at("2026-12-03", 9, 1)))
        assertTrue(a.copy(enabled = true).isDone(at("2026-12-04", 0, 0)))
    }

    @Test fun futureSkippedManagedAlarmIsKept() {
        val a = Alarm("a", 8, 0, date = "2026-12-04", managedBy = "sleep_assistant", enabled = false)
        assertFalse(a.isDone(at("2026-12-03", 12, 0)))
    }

    @Test fun handSetRepeatingUndatedOrSnoozedAlarmsAreNeverDone() {
        val later = at("2026-12-05", 0, 0)
        assertFalse(Alarm("a", 8, 0, date = "2026-12-03").isDone(later))
        assertFalse(Alarm("a", 8, 0, days = setOf(1), date = "2026-12-03", managedBy = "x").isDone(later))
        assertFalse(Alarm("a", 8, 0, managedBy = "x", enabled = false).isDone(later))
        assertFalse(Alarm("a", 8, 0, date = "2026-12-03", managedBy = "x", snoozedUntil = later + 1).isDone(later))
    }
}
