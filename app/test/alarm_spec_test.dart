import 'package:flutter_test/flutter_test.dart';
import 'package:ha_sidecar/platform/kiosk_platform.dart';
import 'package:ha_sidecar/ui/pages/alarms_page.dart';

void main() {
  group('AlarmSpec', () {
    test('date, manager and hand edits survive the platform map', () {
      final a = AlarmSpec.fromMap({
        'id': 'sleep_pasi_fb_20261130_main',
        'hour': 5,
        'minute': 5,
        'days': <int>[],
        'label': 'Büro · Pasi',
        'enabled': true,
        'date': '2026-11-30',
        'managed_by': 'sleep_tracker',
        'edited_at': 0,
      });
      expect(a.managed, isTrue);
      expect(a.date, '2026-11-30');
      final back = AlarmSpec.fromMap(a.toMap());
      expect(back.date, a.date);
      expect(back.managedBy, 'sleep_tracker');
      expect(back.editedAt, 0);
    });

    test('maps from older apps / HA without the new fields', () {
      final a = AlarmSpec.fromMap({'id': 'x', 'hour': 7, 'minute': 0});
      expect(a.date, isNull);
      expect(a.managed, isFalse);
      expect(a.editedAt, 0);
    });

    test('a hand edit keeps date and manager and marks the edit', () {
      const a = AlarmSpec(
        id: 'm',
        hour: 5,
        minute: 5,
        date: '2026-11-30',
        managedBy: 'sleep_tracker',
      );
      final before = DateTime.now().millisecondsSinceEpoch;
      final off = a.editedByUser(enabled: false);
      expect(off.enabled, isFalse);
      expect(off.date, '2026-11-30');
      expect(off.managedBy, 'sleep_tracker');
      expect(off.editedAt, greaterThanOrEqualTo(before));
      final moved = a.editedByUser(hour: 6, minute: 0);
      expect([moved.hour, moved.minute, moved.date], [6, 0, '2026-11-30']);
    });

    test('making it repeating drops the date', () {
      const a = AlarmSpec(id: 'm', hour: 5, minute: 5, date: '2026-11-30');
      expect(a.editedByUser(days: [1, 2]).date, isNull);
    });

    test('a hand edit can set and clear the date of a one-shot', () {
      const a = AlarmSpec(id: 'o', hour: 7, minute: 0);
      final dated = a.editedByUser(date: '2026-12-24');
      expect(dated.date, '2026-12-24');
      expect(dated.editedByUser(hour: 8).date, '2026-12-24');
      expect(dated.editedByUser(clearDate: true).date, isNull);
      // a weekday wins over a date passed along with it
      expect(a.editedByUser(days: [3], date: '2026-12-24').date, isNull);
    });

    test('a hand edit keeps "skip next" of a repeating alarm', () {
      const a = AlarmSpec(
        id: 'r',
        hour: 6,
        minute: 30,
        days: [1, 2, 3, 4, 5],
        skipNext: true,
      );
      expect(a.editedByUser(hour: 7).skipNext, isTrue);
      expect(a.editedByUser(skipNext: false).skipNext, isFalse);
      expect(a.editedByUser(days: [6]).toMap()['skip_next'], isTrue);
    });

    test('only an enabled dated one-shot without a next ring has expired', () {
      const passed = AlarmSpec(id: 'p', hour: 5, minute: 0, date: '2020-01-01');
      expect(passed.expired, isTrue);
      expect(
        const AlarmSpec(
          id: 'p',
          hour: 5,
          minute: 0,
          date: '2020-01-01',
          enabled: false,
        ).expired,
        isFalse,
      );
      expect(
        const AlarmSpec(
          id: 'f',
          hour: 5,
          minute: 0,
          date: '2099-01-01',
          next: 4070908800000,
        ).expired,
        isFalse,
      );
      expect(const AlarmSpec(id: 'n', hour: 5, minute: 0).expired, isFalse);
    });
  });

  group('compareAlarms', () {
    test('upcoming alarms first by next ring, the rest by time of day', () {
      const alarms = [
        AlarmSpec(id: 'off-late', hour: 22, minute: 0, enabled: false),
        AlarmSpec(id: 'tomorrow-early', hour: 5, minute: 0, next: 300),
        AlarmSpec(id: 'passed', hour: 6, minute: 0, date: '2020-01-01'),
        AlarmSpec(id: 'today-late', hour: 21, minute: 0, next: 100),
        AlarmSpec(id: 'off-early', hour: 4, minute: 0, enabled: false),
        AlarmSpec(id: 'soon', hour: 23, minute: 0, next: 200),
      ];
      final sorted = [...alarms]..sort(compareAlarms);
      expect(sorted.map((a) => a.id), [
        'today-late',
        'soon',
        'tomorrow-early',
        'off-early',
        'passed',
        'off-late',
      ]);
    });
  });
}
