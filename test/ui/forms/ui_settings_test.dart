// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/configuration_file.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:nmea_dashboard/ui/forms/ui_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Satisfy the wakelock Pigeon channel so setKeepScreenAwake() doesn't throw.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  });

  group('UiSettingsPage', () {
    late UiSettings settings;
    late Settings appSettings;

    Future<void> pumpForm(
      WidgetTester tester, {
      Map<String, Object> initialPrefs = const {},
      TestNavObserver? observer,
    }) async {
      // DropdownButtonFormField renders all items off-screen for accessibility, which
      // causes layout overflow assertions in narrow test environments. Suppress them.
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (details.exception is FlutterError &&
            details.exception.toString().contains('overflowed')) {
          return;
        }
        originalOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = originalOnError);

      SharedPreferences.setMockInitialValues(initialPrefs);
      appSettings = Settings(
        await SharedPreferences.getInstance(),
        '[{"name":"Wind","layout":"wind","cells":[]}]',
        PackageInfo(appName: 'Test', packageName: 'test', version: '1', buildNumber: '1'),
      );
      settings = appSettings.ui;
      await tester.pumpWidget(
        ChangeNotifierProvider<Settings>.value(
          value: appSettings,
          child: MaterialApp(
            navigatorObservers: [?observer],
            home: UiSettingsPage(settings: settings),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('configuration import refreshes the open UI form before Save', (tester) async {
      await pumpForm(tester);
      settings.setFonts(valueFont: 'Orbitron');
      final file = ConfigurationFile.capture(appSettings, {
        ConfigurationSection.userInterface,
      }).toText();
      settings.setFonts(valueFont: 'Lexend');
      await tester.pumpAndSettle();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DeviceServices.channel,
        (call) async => file,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          DeviceServices.channel,
          null,
        ),
      );
      await tester.tap(find.byTooltip('Configuration files'));
      await tester.pumpAndSettle();
      expect(find.text('Export configuration'), findsOneWidget);
      await tester.tap(find.text('Import configuration'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(settings.valueFont, 'Orbitron');
      expect(find.text('Orbitron'), findsOneWidget);
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(settings.valueFont, 'Orbitron');
    });

    testWidgets('system bars save independently; leaving without Save preserves settings', (
      tester,
    ) async {
      await pumpForm(tester);
      final scrollable = find
          .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      Future<void> toggle(String text) async {
        final label = find.text('$text:');
        await tester.scrollUntilVisible(label, 150, scrollable: scrollable);
        final row = find.ancestor(of: label, matching: find.byType(Row)).last;
        await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
        await tester.pump();
      }

      await toggle('Show top status bar');
      expect(settings.showStatusBar, isTrue);
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(settings.showStatusBar, isFalse);
      expect(settings.showNavigationBar, isTrue);
      final prefs = await SharedPreferences.getInstance();
      final restored = UiSettings(prefs);
      expect(restored.showStatusBar, isFalse);
      expect(restored.showNavigationBar, isTrue);
    });

    testWidgets('shows max heading below heading font', (tester) async {
      await pumpForm(tester);
      final headingFontY = tester.getTopLeft(find.text('Heading font:')).dy;
      final maxHeadingY = tester.getTopLeft(find.text('Max heading:')).dy;
      expect(maxHeadingY, greaterThan(headingFontY));
      expect(find.text('Medium'), findsOneWidget);
    });

    testWidgets('shows max heading value from settings', (tester) async {
      await pumpForm(tester, initialPrefs: {'ui_max_heading_height': 24});
      expect(find.text('Small'), findsOneWidget);
    });

    testWidgets('SAVE persists max heading and pops navigator', (tester) async {
      final observer = TestNavObserver();
      await pumpForm(tester, observer: observer);

      await tester.tap(find.byType(DropdownButtonFormField<HeadingSize>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Large').last);
      await tester.pumpAndSettle();
      // Selecting from the dropdown menu pops its own route, so count only the save.
      final popsBefore = observer.popCount;
      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(observer.popCount, popsBefore + 1);
      expect(settings.maxHeading, HeadingSize.large);
    });
  });
}
