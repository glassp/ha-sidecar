import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_sidecar/app_controller.dart';
import 'package:ha_sidecar/platform/kiosk_platform.dart';
import 'package:ha_sidecar/ui/pages/alarms_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlatform extends Fake implements KioskPlatform {
  FakePlatform(this.alarms);
  final List<AlarmSpec> alarms;
  final removed = <String>[];

  @override
  Future<DeviceStatus> getStatus() async => DeviceStatus({});
  @override
  Future<List<AlarmSpec>> getAlarms() async => alarms;
  @override
  Future<void> removeAlarm(String id, {bool byUser = false}) async {
    removed.add(id);
    alarms.removeWhere((a) => a.id == id);
  }
}

void main() {
  testWidgets('passed and managed alarms are marked, filtered and cleaned up', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    EasyLocalization.logger.enableLevels = [];
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2000);
    final platform = FakePlatform([
      const AlarmSpec(id: 'own', hour: 7, minute: 0, next: 1),
      const AlarmSpec(
        id: 'sleep',
        hour: 5,
        minute: 5,
        date: '2020-11-30',
        managedBy: 'sleep_assistant',
      ),
    ]);
    final c = AppController(platform: platform);
    await c.refresh();

    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        child: Builder(
          builder: (context) => MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            home: AlarmsPage(controller: c),
          ),
        ),
      ),
    );
    // the translations load from the asset bundle, which needs real time
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();

    expect(
      find.textContaining('passed · managed by sleep assistant'),
      findsOneWidget,
    );
    // the year shows because it is not this year
    expect(find.textContaining('30/11/2020'), findsOneWidget);
    expect(find.text('Remove past alarms'), findsOneWidget);
    final switches = tester
        .widgetList<Switch>(
          find.descendant(
            of: find.byType(Dismissible),
            matching: find.byType(Switch),
          ),
        )
        .toList();
    // sorted: the upcoming alarm first, the passed one after it with its switch disabled
    expect(switches.map((s) => s.onChanged != null), [true, false]);

    await tester.tap(find.text('Show managed alarms'));
    await tester.pump();
    expect(c.showManagedAlarms, isFalse);
    expect(
      (await SharedPreferences.getInstance()).getBool('show_managed_alarms'),
      isFalse,
    );
    expect(find.text('Show managed alarms (1 hidden)'), findsOneWidget);
    expect(find.textContaining('sleep assistant'), findsNothing);
    expect(find.text('Remove past alarms'), findsNothing);

    await tester.tap(find.text('Show managed alarms (1 hidden)'));
    await tester.pump();
    await tester.tap(find.text('Remove past alarms'));
    await tester.pump();
    expect(platform.removed, ['sleep']);
    expect(find.text('Remove past alarms'), findsNothing);
    expect(find.text('Show managed alarms'), findsNothing);
  });
}
