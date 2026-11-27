"""Alarm commands: dated one-shots, the managed marker and the alarms sensor.

Need the Home Assistant package (the lab venv has it): `python -m pytest tests/test_alarms.py`.
"""

import sys
import unittest
from datetime import date, time
from pathlib import Path
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).parent.parent))

try:
    from custom_components.ha_sidecar import SERVICES, _build_command
    from custom_components.ha_sidecar.sensor import AlarmsSensor
    from homeassistant.exceptions import ServiceValidationError
    import voluptuous as vol

    HAVE_HA = True
except ImportError:  # pragma: no cover
    HAVE_HA = False


def _set(**data):
    return SERVICES["set_alarm"]({"device_id": ["dev"], **data})


@unittest.skipUnless(HAVE_HA, "needs homeassistant")
class SetAlarmTest(unittest.TestCase):
    def test_a_dated_one_shot_carries_the_date_and_the_manager(self):
        cmd, payload = _build_command(
            "set_alarm", _set(time="05:05", date="2026-11-30", managed_by="sleep_tracker", alarm_id="a")
        )
        self.assertEqual(cmd, "set_alarm")
        a = payload["alarm"]
        self.assertEqual((a["id"], a["hour"], a["minute"], a["days"]), ("a", 5, 5, []))
        self.assertEqual(a["date"], "2026-11-30")
        self.assertEqual(a["managed_by"], "sleep_tracker")
        self.assertEqual(a["edited_at"], 0)  # a remote update clears the hand-edit mark

    def test_without_date_and_manager_nothing_changes_for_existing_callers(self):
        a = _build_command("set_alarm", _set(time=time(7, 30), days=["mon", "fri"]))[1]["alarm"]
        self.assertIsNone(a["date"])
        self.assertEqual(a["managed_by"], "")
        self.assertEqual(a["days"], [1, 5])
        self.assertEqual(a["id"], "ha-0730-mon-fri")

    def test_date_and_days_together_are_refused(self):
        with self.assertRaises(ServiceValidationError):
            _build_command("set_alarm", _set(time="07:00", days=["mon"], date=date(2026, 11, 30)))

    def test_a_bad_date_is_refused_by_the_schema(self):
        with self.assertRaises(vol.Invalid):
            _set(time="07:00", date="30.11.2026")


@unittest.skipUnless(HAVE_HA, "needs homeassistant")
class AlarmsSensorTest(unittest.TestCase):
    def test_attributes_show_date_manager_and_hand_edits(self):
        sensor = AlarmsSensor.__new__(AlarmsSensor)
        state = {
            "alarms": [
                {"id": "m", "hour": 5, "minute": 5, "days": [], "label": "Büro", "enabled": False,
                 "date": "2026-11-30", "managed_by": "sleep_tracker", "edited_at": 1796000000000, "next": None},
                {"id": "own", "hour": 7, "minute": 0, "days": [1], "label": "", "enabled": True},
            ]
        }
        type(sensor)._state = property(lambda self: state)
        try:
            attrs = sensor.extra_state_attributes["alarms"]
        finally:
            del type(sensor)._state
        self.assertEqual(attrs[0]["date"], "2026-11-30")
        self.assertEqual(attrs[0]["managed_by"], "sleep_tracker")
        self.assertTrue(attrs[0]["edited_at"].startswith("2026-"))
        self.assertIsNone(attrs[1]["date"])
        self.assertIsNone(attrs[1]["managed_by"])
        self.assertIsNone(attrs[1]["edited_at"])


if __name__ == "__main__":
    unittest.main()
