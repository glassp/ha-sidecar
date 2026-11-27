import 'package:flutter_test/flutter_test.dart';
import 'package:ha_sidecar/platform/kiosk_platform.dart';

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
  });
}
