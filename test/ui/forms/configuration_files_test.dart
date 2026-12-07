// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/configuration_file.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/ui/forms/configuration_files.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Settings settings;
  late List<MethodCall> calls;
  String? opened;
  setUp(() async {
    calls = [];
    opened = null;
    SharedPreferences.setMockInitialValues({});
    settings = Settings(
      await SharedPreferences.getInstance(),
      '[{"name":"Original","layout":"wind","cells":[]}]',
      PackageInfo(appName: 'Test', packageName: 'test', version: '1', buildNumber: '1'),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      DeviceServices.channel,
      (call) async {
        calls.add(call);
        return call.method == 'openPages' ? opened : true;
      },
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      DeviceServices.channel,
      null,
    );
  });

  Future<void> mount(WidgetTester tester, {Size size = const Size(800, 600)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ChangeNotifierProvider<Settings>.value(
        value: settings,
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: const [ConfigurationFilesButton()]),
            body: const Text('Dashboard'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String action) async {
    await tester.tap(find.byTooltip('Configuration files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(action));
    await tester.pumpAndSettle();
  }

  Future<void> toggle(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('file import previews, cancels and adds without replacing existing pages', (
    tester,
  ) async {
    final pageSettings = settings.pages;
    pageSettings.replacePages([DataPageSpec('Existing', [], layout: 'wind')]);
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(DeviceServices.channel, (
      call,
    ) async {
      calls.add(call);
      if (call.method == 'openPages') {
        return '{"format":"nmea-dashboard-pages","version":1,"pages":[{"name":"Imported","layout":"wind","cells":[]}]}';
      }
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DeviceServices.channel,
        null,
      ),
    );
    await mount(tester);
    Future<void> openImport() async {
      await tester.tap(find.byTooltip('Configuration files'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import configuration'));
      await tester.pumpAndSettle();
    }

    await openImport();
    expect(find.text('Import configuration'), findsOneWidget);
    expect(pageSettings.dataPageSpecs.length, 1);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(pageSettings.dataPageSpecs.single.name, 'Existing');
    await openImport();
    await tester.tap(find.text('Replace all pages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add pages').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(pageSettings.dataPageSpecs.map((page) => page.name), ['Existing', 'Imported']);
    await tester.tap(find.byTooltip('Configuration files'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export configuration'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    final saved = calls.last.arguments as Map;
    expect(saved['name'], 'NMEA_Dashboard_Configuration.json');
    expect(ConfigurationFile.parse(saved['text']).pages.length, 2);
  });

  testWidgets('export supports pages only and small landscape scrolling', (tester) async {
    await mount(tester, size: const Size(800, 400));
    await open(tester, 'Export configuration');
    await toggle(tester, 'Calculated values'); // Final section is reachable.
    await toggle(tester, 'Select all'); // Restore all sections.
    await toggle(tester, 'Select all'); // Clear selection.
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Export')).onPressed, isNull);
    await toggle(tester, 'Pages');
    await tester.tap(find.text('Export'));
    await tester.pumpAndSettle();
    final saved = calls.singleWhere((call) => call.method == 'saveDocument').arguments as Map;
    expect(saved['name'], 'NMEA_Dashboard_Configuration.json');
    expect(ConfigurationFile.parse(saved['text']).sections, {ConfigurationSection.pages});
    expect(find.text('Configuration exported'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selective import previews, cancels, then applies only the chosen section', (
    tester,
  ) async {
    settings.network.set(port: 2001);
    settings.pages.replacePages([DataPageSpec('Imported', [], layout: 'wind')]);
    opened = ConfigurationFile.capture(settings, ConfigurationSection.values.toSet()).toText();
    settings.network.set(port: 4444);
    settings.pages.replacePages([DataPageSpec('Keep this page', [], layout: 'wind')]);
    await mount(tester);
    Future<void> preview() async {
      await open(tester, 'Import configuration');
      await toggle(tester, 'Select all');
      await toggle(tester, 'Network');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
    }

    await preview();
    expect(find.text('Apply imported configuration?'), findsOneWidget);
    expect(settings.network.port, 4444);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(settings.network.port, 4444);
    await preview();
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(settings.network.port, 2001);
    expect(settings.pages.dataPageSpecs.single.name, 'Keep this page');
    expect(find.text('Configuration imported'), findsOneWidget);
  });

  testWidgets('invalid input or cancelling document selection changes nothing', (tester) async {
    await mount(tester);
    final before = ConfigurationFile.capture(
      settings,
      ConfigurationSection.values.toSet(),
    ).toText();
    await open(tester, 'Import configuration'); // Picker cancellation.
    expect(find.text('Continue'), findsNothing);
    opened = '{"format":"nmea-dashboard-configuration","version":999,"sections":{}}';
    await open(tester, 'Import configuration');
    expect(find.textContaining('Unsupported configuration-file version'), findsOneWidget);
    expect(
      ConfigurationFile.capture(settings, ConfigurationSection.values.toSet()).toText(),
      before,
    );
  });
}
