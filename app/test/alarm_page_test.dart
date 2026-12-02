import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_sidecar/app_controller.dart';
import 'package:ha_sidecar/platform/kiosk_platform.dart';
import 'package:ha_sidecar/ui/pages/alarm_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlatform extends Fake implements KioskPlatform {
  FakePlatform(this.ringing);
  final Map<String, dynamic> ringing;
  final calls = <String>[];

  @override
  Future<DeviceStatus> getStatus() async =>
      DeviceStatus({'ringing_alarm': ringing});
  @override
  Future<List<AlarmSpec>> getAlarms() async => const [];
  @override
  Future<void> upAlarm() async => calls.add('up');
  @override
  Future<void> stopAlarm() async => calls.add('stop');
  @override
  Future<void> closeUi(String route) async => calls.add('close');
}

Future<FakePlatform> _show(
  WidgetTester tester,
  Map<String, dynamic> ringing,
) async {
  SharedPreferences.setMockInitialValues({});
  await EasyLocalization.ensureInitialized();
  EasyLocalization.logger.enableLevels = [];
  addTearDown(tester.view.reset);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 1400);
  final platform = FakePlatform(ringing);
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
          home: AlarmPage(controller: c),
        ),
      ),
    ),
  );
  // the translations load from the asset bundle, which needs real time
  for (var i = 0; i < 20 && find.byType(FilledButton).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
  return platform;
}

void main() {
  testWidgets('only a managed alarm offers "I\'m up", which skips the rest', (
    tester,
  ) async {
    await _show(tester, {
      'kind': 'alarm',
      'id': 'own',
      'label': '',
      'managed_by': '',
    });
    expect(find.byKey(const Key('alarm-up')), findsNothing);
    expect(find.text('Dismiss'), findsOneWidget);

    final platform = await _show(tester, {
      'kind': 'alarm',
      'id': 'sleep_pasi_20261202_main',
      'label': 'Home office',
      'managed_by': 'sleep_assistant',
    });
    expect(find.text("I'm up"), findsOneWidget);
    expect(find.text("Turn off the rest of today's alarms"), findsOneWidget);
    await tester.tap(find.byKey(const Key('alarm-up')));
    await tester.pump();
    expect(platform.calls, ['up', 'close']);
  });
}
