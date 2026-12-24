import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_sidecar/app_controller.dart';
import 'package:ha_sidecar/platform/kiosk_platform.dart';
import 'package:ha_sidecar/ui/color_picker.dart';
import 'package:ha_sidecar/ui/pages/glance_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlatform extends Fake implements KioskPlatform {
  @override
  Future<DeviceStatus> getStatus() async => DeviceStatus({
    'cfg': {'glance_color': '#A67B5B'},
  });
  @override
  Future<List<AlarmSpec>> getAlarms() async => const [];
}

Future<void> pumpApp(WidgetTester tester, Widget home) async {
  // a cached load belongs to the previous test's fake clock and would never finish here
  rootBundle.clear();
  SharedPreferences.setMockInitialValues({});
  await EasyLocalization.ensureInitialized();
  EasyLocalization.logger.enableLevels = [];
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
          home: home,
        ),
      ),
    ),
  );
  // the translations load from the asset bundle, which needs real time
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump();
}

void main() {
  test('hex codes', () {
    expect(parseHexColor('#A67B5B'), const Color(0xFFA67B5B));
    expect(parseHexColor(' a67b5b '), const Color(0xFFA67B5B));
    expect(parseHexColor('#fa0'), const Color(0xFFFFAA00));
    for (final bad in ['', '#', '#A67B5', 'coffee', '##A67B5B']) {
      expect(parseHexColor(bad), isNull, reason: bad);
    }
    expect(hexOf(const Color(0xFF00000A)), '#00000A');
  });

  testWidgets('the idle clock uses the chosen color', (tester) async {
    final c = AppController(platform: FakePlatform());
    await c.refresh();
    await pumpApp(tester, GlancePage(controller: c));
    final clock = tester.widget<Text>(
      find.textContaining(RegExp(r'^\d+:\d\d$')),
    );
    expect(clock.style!.color, const Color(0xFFA67B5B));
  });

  group('picker', () {
    late List<String> saved;
    Future<void> open(WidgetTester tester) async {
      saved = [];
      await pumpApp(
        tester,
        Scaffold(
          body: ColorSetting(
            icon: Icons.palette,
            title: 'Clock color',
            value: '#FFFFFF',
            onChanged: saved.add,
          ),
        ),
      );
      await tester.tap(find.text('Clock color'));
      await tester.pumpAndSettle();
    }

    Color preview(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const Key('color-preview')))
        .style!
        .color!;

    testWidgets('a typed hex code is saved exactly', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'a67b5b');
      await tester.pump();
      expect(hexOf(preview(tester)), '#A67B5B');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved, ['#A67B5B']);
    });

    testWidgets('an incomplete hex code cannot be saved', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), '#A67B');
      await tester.pump();
      expect(find.textContaining('Enter a hex code'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(saved, isEmpty);
    });

    testWidgets('preset, shade area and hue slider change the color', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('preset-#A67B5B')));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '#A67B5B',
      );
      final area = tester.getRect(find.byKey(const Key('color-shade')));
      await tester.tapAt(area.topRight + const Offset(-1, 1));
      await tester.pump();
      final vivid = HSVColor.fromColor(preview(tester));
      expect(vivid.saturation, greaterThan(.98));
      expect(vivid.value, greaterThan(.98));
      await tester.tap(find.byType(Slider)); // the middle: 180 degrees
      await tester.pump();
      expect(HSVColor.fromColor(preview(tester)).hue, closeTo(180, 3));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
    });

    testWidgets('fits a small phone', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 480);
      await open(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
