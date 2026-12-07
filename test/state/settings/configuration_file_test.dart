// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/configuration_file.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _package = PackageInfo(
  appName: 'Dashboard',
  packageName: 'test',
  version: '1',
  buildNumber: '32',
);
Settings _settings(SharedPreferences prefs) =>
    Settings(prefs, '[{"name":"Original","layout":"wind","cells":[]}]', _package);
final _all = ConfigurationSection.values.toSet();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late Settings source;
  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    source = _settings(prefs);
  });

  void configure() {
    source.ui.setFonts(valueFont: 'Orbitron', headingFont: 'Kanit');
    source.ui.setMaxHeading(HeadingSize.large);
    source.ui.setNightMode(true);
    source.ui.setDarkTheme(false);
    source.ui.setKeepScreenAwake(true);
    source.ui.setSystemBars(status: false, navigation: false);
    source.ui.setAlarmSilenceTime(const Duration(minutes: 5));
    source.network.set(
      mode: NetworkMode.tcpConnect,
      ipAddress: InternetAddress('192.168.1.8'),
      port: 2001,
      protocol: NetworkProtocol.nmea2000raw,
      requireChecksum: false,
      staleness: const Duration(seconds: 20),
      defaultVariationEnabled: true,
      defaultVariationValue: -8.5,
    );
    source.derived.setElement(
      DerivedDataSpec('Corrected speed', 'network', 'speedOverGround', 'knots', 'add', 0.5),
    );
    source.alarm.setAlarm(
      AlarmSpec('derived', 'Corrected speed', 'warning', 'knots', max: 9, sound: 'twoTone'),
    );
    source.alarm.setNotificationsEnabled(false);
    final route = PageTemplate.routeNavigation.createPage();
    source.pages.replacePages([
      route,
      DataPageSpec('Custom', [
        DataCellSpec('derived', 'Corrected speed', 'current', 'knots', name: 'Boat speed'),
      ]),
    ]);
    source.pages.setStartupPage(route.key);
    source.formatPreferences.recordUsage(Property.speedOverGround.dimension.name, 'knots');
  }

  test(
    'complete configuration round trips to a second tablet and persists after restart',
    () async {
      configure();
      final originalKey = source.pages.dataPageSpecs.first.key;
      final file = ConfigurationFile.capture(source, _all);
      final exported = jsonDecode(file.toText());
      expect(exported['format'], 'nmea-dashboard-configuration');
      expect(file.sections, _all);
      SharedPreferences.setMockInitialValues({
        'ui_first_run': false,
        'ui_max_run_version': 77,
        'history_sample': 'keep',
      });
      final targetPrefs = await SharedPreferences.getInstance();
      final target = _settings(targetPrefs);
      file.apply(target, _all, replacePages: true);
      expect(ConfigurationFile.capture(target, _all).toText(), file.toText());
      expect(target.pages.dataPageSpecs.first.key, isNot(originalKey));
      expect(
        target.derived.derivedDataSpecs.single.key,
        isNot(source.derived.derivedDataSpecs.single.key),
      );
      expect(target.alarm.alarmSpecs.single.key, isNot(source.alarm.alarmSpecs.single.key));
      final restarted = _settings(targetPrefs);
      expect(ConfigurationFile.capture(restarted, _all).toText(), file.toText());
      expect(restarted.ui.firstRun, isFalse);
      expect(restarted.ui.maxRunVersion, 77);
      expect(targetPrefs.getString('history_sample'), 'keep');
      expect(file.toText(), isNot(contains('ui_first_run')));
      expect(file.toText(), isNot(contains('history_sample')));
    },
  );

  test('selective import leaves every unselected section unchanged and network notifies once', () {
    configure();
    final file = ConfigurationFile.capture(source, _all);
    final target = _settings(prefs);
    target.network.set(port: 4444);
    target.ui.setFonts(valueFont: 'Digital');
    final before = ConfigurationFile.capture(target, _all);
    var networkChanges = 0;
    target.network.addListener(() {
      networkChanges++;
    });
    file.apply(target, {ConfigurationSection.userInterface}, replacePages: true);
    expect(target.network.port, 4444);
    expect(networkChanges, 0);
    expect(target.pages.toJson(), jsonEncode(jsonDecode(before.toText())['sections']['pages']));
    file.apply(target, {ConfigurationSection.network}, replacePages: true);
    expect(networkChanges, 1);
    expect(target.network.port, 2001);
    expect(target.ui.valueFont, 'Orbitron');
  });

  test('old page files and clipboard files remain pages-only imports; add preserves startup', () {
    source.pages.replacePages([PageTemplate.sailing.createPage()]);
    final target = _settings(prefs);
    target.pages.replacePages([DataPageSpec('Original', [], layout: 'wind')]);
    target.pages.setStartupPage(target.pages.dataPageSpecs.first.key);
    for (final text in [
      source.pages.exportFile(),
      source.pages.toClipboard(),
      source.pages.toJson(),
    ]) {
      final file = ConfigurationFile.parse('\uFEFF$text');
      expect(file.sections, {ConfigurationSection.pages});
      file.apply(target, {ConfigurationSection.pages}, replacePages: false);
    }
    expect(target.pages.dataPageSpecs.length, 4);
    expect(target.pages.dataPageSpecs.where((p) => p.startup).length, 1);
    expect(target.pages.dataPageSpecs.first.name, 'Original');
  });

  test('dependencies are validated before any selected setting changes', () {
    configure();
    final file = ConfigurationFile.capture(source, _all);
    final target = _settings(prefs);
    target.derived.replaceElements([]);
    target.ui.setNightMode(false);
    final before = ConfigurationFile.capture(target, _all).toText();
    expect(
      () => file.apply(target, {
        ConfigurationSection.pages,
        ConfigurationSection.userInterface,
      }, replacePages: true),
      throwsA(
        isA<FormatException>().having((e) => e.message, 'message', contains('Corrected speed')),
      ),
    );
    expect(ConfigurationFile.capture(target, _all).toText(), before);
    file.apply(target, {
      ConfigurationSection.pages,
      ConfigurationSection.derived,
      ConfigurationSection.alarms,
    }, replacePages: true);
    expect(target.derived.derivedDataSpecs.single.name, 'Corrected speed');
    expect(target.alarm.alarmSpecs.single.element, 'Corrected speed');
    final emptyDefinitions = ConfigurationFile.parse(
      '{"format":"nmea-dashboard-configuration","version":1,"sections":{"derived":[]}}',
    );
    expect(
      () => emptyDefinitions.apply(target, {ConfigurationSection.derived}, replacePages: true),
      throwsFormatException,
    );
    expect(target.derived.derivedDataSpecs.length, 1);
  });

  test('malformed fields, unsupported versions, oversize files and duplicates are rejected', () {
    configure();
    final good = ConfigurationFile.capture(source, _all).toText();
    final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final mutations = <void Function(Map<String, dynamic>)>[
      (json) {
        json['version'] = 99;
      },
      (json) {
        json['sections'] = {};
      },
      (json) {
        json['sections']['future'] = {};
      },
      (json) {
        json['sections']['network']['port'] = 0;
      },
      (json) {
        json['sections']['network']['port'] = 65536;
      },
      (json) {
        json['sections']['network']['address'] = 'not an address';
      },
      (json) {
        json['sections']['network']['protocol'] = 'future';
      },
      (json) {
        json['sections']['network']['stalenessSeconds'] = -1;
      },
      (json) {
        json['sections']['userInterface']['valueFont'] = 'Unknown';
      },
      (json) {
        json['sections']['userInterface']['showStatusBar'] = 'false';
      },
      (json) {
        json['sections']['userInterface']['formatUsage'] = {
          'speed': {'bogus': 1},
        };
      },
      (json) {
        json['sections']['pages'][0]['layout'] = 'future';
      },
      (json) {
        json['sections']['derived'].add(json['sections']['derived'][0]);
      },
      (json) {
        json['sections']['derived'][0]['inputSource'] = 'derived';
      },
      (json) {
        json['sections']['alarms']['definitions'][0]['min'] = 50;
      },
    ];
    for (final mutate in mutations) {
      final json = jsonDecode(good) as Map<String, dynamic>;
      mutate(json);
      expect(() => ConfigurationFile.parse(jsonEncode(json)), throwsFormatException);
      expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
    }
    for (final text in ['{', '{}', '[]', ' ' * (ConfigurationFile.maxBytes + 1)]) {
      expect(() => ConfigurationFile.parse(text), throwsFormatException);
    }
  });

  test('invalid alarm units cannot cause a partial import', () {
    configure();
    final json = jsonDecode(ConfigurationFile.capture(source, _all).toText());
    json['sections']['alarms']['definitions'][0]['format'] = 'feet';
    final file = ConfigurationFile.parse(jsonEncode(json));
    final before = source.pages.toJson();
    expect(() => file.apply(source, _all, replacePages: true), throwsFormatException);
    expect(source.pages.toJson(), before);
  });
}
