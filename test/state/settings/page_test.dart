// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pageJson1 =
    '[{"name":"p1","cells":[{"source":"network","element":"depth","type":"current","format":"feet"}]}]';
const _pageJson2 =
    '[{"name":"p2","cells":[{"source":"local","element":"time","type":"current","format":"hhmm"}]}]';

const _clipboardJson = '{"kind":"pages","data":$_pageJson2}';

Future<SharedPreferences> _prefs([Map<String, Object> initial = const {}]) async {
  SharedPreferences.setMockInitialValues(initial);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Satisfy the wakelock Pigeon channel so setKeepScreenAwake() doesn't throw.
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (_) async => const StandardMessageCodec().encodeMessage(<Object?>[null]),
    );
  });

  test('bar settings persist per page and fresh templates use the intended defaults', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final navigation = PageTemplate.navigation.createPage();
    final sailing = PageTemplate.sailing.createPage();
    expect(navigation.windBar, 'crossTrack');
    expect(navigation.windCells![6].element, 'waypointName');
    expect(navigation.showWaypointName, isNull);
    expect(sailing.windBar, 'rudder');
    settings.replacePages([navigation, sailing]);
    final restored = PageSettings(prefs, _pageJson1).dataPageSpecs.toList();
    expect(restored.first.windBar, 'crossTrack');
    expect(restored.last.windBar, 'rudder');
    expect(
      PageSettings.pageFromClipboard(
        PageSettings.pageToClipboard(restored.first),
      )!.windCells![6].element,
      'waypointName',
    );
    final legacy = DataPageSpec.fromJson({'name': 'Old', 'cells': [], 'layout': 'wind'});
    expect(legacy.windBar, isNull);
    expect(legacy.showWaypointName, isNull);
  });

  test('stacked swap persists complete definitions without changing other page settings', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final readings = [
      DataCellSpec(
        'network',
        'speedOverGround',
        'average',
        'knots',
        name: 'Boat speed',
        statsInterval: 'fifteenSec',
      ),
      DataCellSpec('network', 'depthWithOffset', 'current', 'feet', name: 'Waterline depth'),
    ];
    final page = DataPageSpec(
      'Dual',
      [DataCellSpec('network', 'heading', 'current', 'true')],
      layout: 'multiWind',
      multiCells: readings,
      windCenter: 'trueWindSpeed',
      windDampingSeconds: 5,
      multiWind: const MultiWindSpec(depthOnTop: true),
    );
    settings.setPage(page);
    settings.swapMultiCells(page.key);
    expect(page.multiCells!.first, same(readings.last));
    expect(page.multiCells!.last, same(readings.first));
    final restoredSettings = PageSettings(prefs, _pageJson1);
    final restored = restoredSettings.dataPageSpecs.last;
    expect(restored.multiCells!.first.toJson(), readings.last.toJson());
    expect(restored.multiCells!.last.toJson(), readings.first.toJson());
    expect(restored.windCenter, 'trueWindSpeed');
    expect(restored.windDampingSeconds, 5);
    expect(restored.multiWind!.depthOnTop, isTrue);
    expect(restored.cells.single.element, 'heading');
    restoredSettings.swapMultiCells(restored.key);
    expect(restored.multiCells!.first.element, 'speedOverGround');
    expect(restored.multiCells!.first.statsInterval, 'fifteenSec');
    expect(restored.multiCells!.first.name, 'Boat speed');
    expect(restoredSettings.dataPageSpecs.first.name, 'p1');
  });

  test('legacy stacked swap keeps configured depth reference and units', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    for (final depthOnTop in [false, true]) {
      final page = DataPageSpec(
        'Legacy',
        [],
        layout: 'multiWind',
        multiWind: MultiWindSpec(
          depthOnTop: depthOnTop,
          depthWithOffset: true,
          depthFormat: 'feet',
        ),
      );
      settings.setPage(page);
      expect(page.multiCells, isNull);
      settings.swapMultiCells(page.key);
      expect(page.multiCells!.first.element, 'depthWithOffset');
      expect(page.multiCells!.first.format, 'feet');
      expect(page.multiCells!.last.element, 'speedThroughWater');
      expect(page.multiWind!.depthOnTop, depthOnTop);
    }
  });

  test('stacked cell edits persist independently and retain grid and side cells', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final page = DataPageSpec(
      'Dual',
      [DataCellSpec('network', 'heading', 'current', 'degreesTrue')],
      layout: 'multiWind',
      multiWind: const MultiWindSpec(depthFormat: 'feet', depthWithOffset: true),
      windDampingSeconds: 2,
    );
    settings.setPage(page);
    expect(page.multiCells, isNull);
    final sog = DataCellSpec(
      'network',
      'speedOverGround',
      'average',
      'knots',
      statsInterval: 'fifteenSec',
    );
    settings.updateMultiCell(page.key, 0, sog);
    expect(page.multiCells!.last.element, 'depthWithOffset');
    expect(page.multiCells!.last.format, 'feet');
    final depth = page.multiCells!.last;
    settings.updateCell(
      DataCellSpec('network', 'waterTemperature', 'current', 'celsius', key: depth.key),
    );
    final restored = PageSettings(prefs, _pageJson1).dataPageSpecs.last;
    expect(restored.multiCells!.first.element, 'speedOverGround');
    expect(restored.multiCells!.first.statsInterval, 'fifteenSec');
    expect(restored.multiCells!.last.element, 'waterTemperature');
    expect(restored.cells.single.element, 'heading');
    expect(restored.windDampingSeconds, 2);
    final copy = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(restored))!;
    expect(copy.multiCells!.last.element, 'waterTemperature');
    expect(copy.multiCells!.first.key, isNot(restored.multiCells!.first.key));
  });

  test('wind damping persists per page and survives clipboard copies', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final light = DataPageSpec('Light', [], layout: 'wind', windDampingSeconds: 2);
    final heavy = DataPageSpec('Heavy', [], layout: 'windReadouts', windDampingSeconds: 10);
    settings.replacePages([light, heavy]);
    final restored = PageSettings(prefs, _pageJson1).dataPageSpecs.toList();
    expect(restored.map((p) => p.windDampingSeconds), [2, 10]);
    final copy = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(heavy));
    expect(copy!.windDampingSeconds, 10);
    expect(DataPageSpec.fromJson({'name': 'Old', 'cells': []}).windDampingSeconds, isNull);
    expect(WindDamping.fromSeconds(123), WindDamping.off);
  });

  test('legacy global damping migrates once without replacing explicit page values', () async {
    final prefs = await _prefs({
      'ui_wind_damping_seconds': 5,
      'page_v1': json.encode([
        {'name': 'Old wind', 'layout': 'wind', 'cells': []},
        {'name': 'Configured', 'layout': 'multiWind', 'cells': [], 'windDampingSeconds': 2},
        {'name': 'Grid', 'cells': []},
      ]),
    });
    final settings = PageSettings(prefs, _pageJson1);
    expect(settings.dataPageSpecs.map((p) => p.windDampingSeconds), [5, 2, null]);
    await Future<void>.delayed(Duration.zero);
    expect(prefs.containsKey('ui_wind_damping_seconds'), isFalse);
    expect(PageSettings(prefs, _pageJson1).dataPageSpecs.map((p) => p.windDampingSeconds), [
      5,
      2,
      null,
    ]);
    expect(DataPageSpec('New', [], layout: 'wind').windDampingSeconds, isNull);
  });

  test('template copies and edited side cells persist without replacing existing pages', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final original = settings.dataPageSpecs.single;
    final first = PageTemplate.sailing.createPage();
    final second = PageTemplate.sailing.createPage();
    expect(first.key, isNot(second.key));
    expect(first.windCells!.first.key, isNot(second.windCells!.first.key));
    settings.setPage(first);
    settings.setPage(second);
    final cell = first.windCells!.first;
    settings.updateCell(
      DataCellSpec('network', 'depthUncalibrated', 'current', 'feet', key: cell.key),
    );
    expect(second.windCells!.first.element, 'speedThroughWater');
    expect(settings.lookupByKey(original.key), same(original));
    final restored = PageSettings(prefs, _pageJson1);
    expect(restored.dataPageSpecs.length, 3);
    expect(restored.dataPageSpecs.elementAt(1).windCells!.first.format, 'feet');
    expect(restored.dataPageSpecs.elementAt(2).windCells!.first.element, 'speedThroughWater');
    expect(restored.dataPageSpecs.first.cells.single.element, 'depth');
  });

  test('Navigation COG off survives preferences reload', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    final template = PageTemplate.navigation.createPage();
    settings.setPage(
      DataPageSpec(
        'Nav',
        [],
        layout: template.layout,
        windCells: template.windCells,
        navigation: const NavigationSpec(showCog: false),
      ),
    );
    final restored = PageSettings(prefs, _pageJson1);
    expect(restored.dataPageSpecs.last.navigation!.showCog, isFalse);
  });

  test('loads defaults when prefs are empty', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    expect(s.dataPageSpecs.length, 1);
    expect(s.dataPageSpecs.first.name, 'p1');
  });

  test('restores dual layout and field options from persisted preferences', () async {
    final prefs = await _prefs();
    final settings = PageSettings(prefs, _pageJson1);
    settings.setPage(
      DataPageSpec(
        'Dual',
        [],
        layout: 'multiWind',
        multiWind: const MultiWindSpec(
          depthOnTop: true,
          speedFormat: 'metersPerSec',
          depthFormat: 'feet',
          depthWithOffset: true,
        ),
      ),
    );
    final savedJson = prefs.getString('page_v1')!;
    final restarted = PageSettings(await _prefs({'page_v1': savedJson}), _pageJson1);
    final restored = restarted.dataPageSpecs.last;
    expect(restored.layout, 'multiWind');
    expect(restored.multiWind?.depthOnTop, true);
    expect(restored.multiWind?.speedFormat, 'metersPerSec');
    expect(restored.multiWind?.depthFormat, 'feet');
    expect(restored.multiWind?.depthWithOffset, true);
    expect(restarted.dataPageSpecs.first.name, 'p1');
  });

  test('loads from prefs when prefs contain valid JSON', () async {
    final s = PageSettings(await _prefs({'page_v1': _pageJson2}), _pageJson1);
    expect(s.dataPageSpecs.first.name, 'p2');
  });

  test('falls back to defaults when prefs contain invalid JSON', () async {
    final s = PageSettings(await _prefs({'page_v1': 'not json'}), _pageJson1);
    expect(s.dataPageSpecs.first.name, 'p1');
  });

  test('falls back to defaults when prefs contain an empty page list', () async {
    // minimumLength: 1 means an empty list is rejected.
    final s = PageSettings(await _prefs({'page_v1': '[]'}), _pageJson1);
    expect(s.dataPageSpecs.first.name, 'p1');
  });

  test('selectedPageIndex is null before any explicit selection', () async {
    expect(PageSettings(await _prefs(), _pageJson1).selectedPageIndex, isNull);
  });

  test('selectPage makes selectedPageIndex return the right index', () async {
    const twoPages =
        '[{"name":"a","cells":[{"source":"network","element":"depth","type":"current","format":"feet"}]},'
        '{"name":"b","cells":[{"source":"network","element":"depth","type":"current","format":"feet"}]}]';
    final s = PageSettings(await _prefs(), twoPages);
    s.selectPage(1);
    expect(s.selectedPageIndex, 1);
    s.selectPage(0);
    expect(s.selectedPageIndex, 0);
  });

  test('lookupByKey finds a page by its key', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    final page = s.dataPageSpecs.first;
    expect(s.lookupByKey(page.key), page);
  });

  test('lookupByKey returns null for an unknown key', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    expect(s.lookupByKey(const SpecKey(99999)), isNull);
  });

  test('setPage adds a new page, selects it, persists, and notifies', () async {
    final p = await _prefs();
    final s = PageSettings(p, _pageJson1);
    int count = 0;
    s.addListener(() => count++);
    s.setPage(DataPageSpec('new page', []));
    expect(s.dataPageSpecs.length, 2);
    expect(s.selectedPageIndex, 1);
    expect(p.getString('page_v1'), isNotNull);
    expect(count, 1);
  });

  test('setPage replaces an existing page without changing selection', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    final existing = s.dataPageSpecs.first;
    s.selectPage(0);
    s.setPage(DataPageSpec('updated', [], key: existing.key));
    expect(s.dataPageSpecs.length, 1);
    expect(s.dataPageSpecs.first.name, 'updated');
    expect(s.selectedPageIndex, 0);
  });

  test('removePage removes a page, persists, and notifies', () async {
    final p = await _prefs();
    final s = PageSettings(p, _pageJson1);
    int count = 0;
    s.addListener(() => count++);
    s.removePage(s.dataPageSpecs.first);
    expect(s.dataPageSpecs, isEmpty);
    expect(count, 1);
  });

  test('replacePages replaces all pages, persists, and notifies', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    int count = 0;
    s.addListener(() => count++);
    s.replacePages([DataPageSpec('page a', []), DataPageSpec('page b', [])]);
    final specs = s.dataPageSpecs.toList();
    expect(specs.length, 2);
    expect(specs[0].name, 'page a');
    expect(specs[1].name, 'page b');
    expect(count, 1);
  });

  test('updateCell updates a cell in the containing page', () async {
    final s = PageSettings(await _prefs({'page_v1': _pageJson1}), _pageJson1);
    final page = s.dataPageSpecs.first;
    final cellKey = page.cells.first.key;
    s.updateCell(DataCellSpec('local', 'time', 'current', 'hhmm', key: cellKey));
    expect(page.cells.first.source, 'local');
    expect(page.cells.first.element, 'time');
  });

  test('useClipboard with valid JSON replaces pages, clears selection, and notifies', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    s.selectPage(0);
    int count = 0;
    s.addListener(() => count++);
    expect(s.useClipboard(_clipboardJson), isTrue);
    expect(s.dataPageSpecs.first.name, 'p2');
    expect(s.selectedPageIndex, isNull);
    expect(count, 1);
  });

  test('useClipboard with invalid JSON makes no changes', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    int count = 0;
    s.addListener(() => count++);
    expect(s.useClipboard('not json'), isFalse);
    expect(s.dataPageSpecs.first.name, 'p1');
    expect(count, 0);
  });

  test('useClipboard with dryRun validates but makes no changes', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    int count = 0;
    s.addListener(() => count++);
    expect(s.useClipboard(_clipboardJson, dryRun: true), isTrue);
    expect(s.dataPageSpecs.first.name, 'p1');
    expect(count, 0);
  });

  test('useClipboard rejects unwrapped or wrong kind JSON', () async {
    final s = PageSettings(await _prefs(), _pageJson1);
    expect(s.useClipboard(_pageJson2), isFalse);
    expect(s.useClipboard('{"kind":"alarms","data":$_pageJson2}'), isFalse);
    expect(s.dataPageSpecs.first.name, 'p1');
  });

  test('toClipboard round-trips through useClipboard', () async {
    final s1 = PageSettings(await _prefs(), _pageJson1);
    final s2 = PageSettings(await _prefs(), _pageJson2);
    expect(s2.useClipboard(s1.toClipboard()), isTrue);
    expect(s2.dataPageSpecs.first.name, 'p1');
  });

  test('toClipboard includes grid layout for each page', () async {
    final settings = PageSettings(await _prefs(), _pageJson1);
    final data = (json.decode(settings.toClipboard()) as Map<String, dynamic>)['data'] as List;
    expect(data.single['layout'], 'grid');
  });

  group('page clipboard', () {
    test('round-trips a page', () {
      final spec = DataPageSpec('p', [DataCellSpec('local', 'time', 'current', 'hhmm')]);
      final parsed = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(spec));
      expect(parsed, isNotNull);
      expect(parsed!.name, 'p');
      expect(parsed.cells.single.element, 'time');
      expect(parsed.key, isNot(spec.key));
    });

    test('includes grid layout', () {
      final text = PageSettings.pageToClipboard(DataPageSpec('p', []));
      expect((json.decode(text) as Map<String, dynamic>)['data']['layout'], 'grid');
    });

    test('rejects pages, cells, unwrapped and invalid json', () {
      final cell = DataCellSpec('local', 'time', 'current', 'hhmm');
      expect(PageSettings.pageFromClipboard(_clipboardJson), isNull);
      expect(PageSettings.pageFromClipboard(PageSettings.cellToClipboard(cell)), isNull);
      expect(PageSettings.pageFromClipboard('{"name":"p","cells":[]}'), isNull);
      expect(PageSettings.pageFromClipboard('{"kind":"page","data":{"name":"p"}}'), isNull);
      expect(PageSettings.pageFromClipboard('not json'), isNull);
    });
  });

  group('cell clipboard', () {
    test('round-trips cells', () {
      for (final spec in [
        DataCellSpec('local', 'time', 'current', 'hhmm'),
        DataCellSpec('network', 'depth', 'current', 'feet', name: 'Deep'),
        DataCellSpec('network', 'depth', 'average', 'feet', statsInterval: 'oneMin'),
        DataCellSpec('network', 'depth', 'history', 'feet', historyInterval: 'twoHours'),
      ]) {
        final parsed = PageSettings.cellFromClipboard(PageSettings.cellToClipboard(spec));
        expect(parsed, isNotNull);
        expect(parsed!.toJson(), spec.toJson());
        expect(parsed.key, isNot(spec.key));
      }
    });

    test('rejects pages, unwrapped and invalid json', () {
      const cell = '{"source":"local","element":"time","type":"current","format":"hhmm"}';
      expect(PageSettings.cellFromClipboard('{"kind":"cell","data":$cell}'), isNotNull);
      expect(PageSettings.cellFromClipboard(cell), isNull);
      expect(PageSettings.cellFromClipboard(_clipboardJson), isNull);
      expect(PageSettings.cellFromClipboard('{"kind":"page","data":$cell}'), isNull);
      expect(PageSettings.cellFromClipboard('{"kind":"cell","data":[$cell]}'), isNull);
      expect(PageSettings.cellFromClipboard('not json'), isNull);
    });
  });

  test('toJson round-trips through construction', () async {
    final s1 = PageSettings(await _prefs(), _pageJson1);
    s1.setPage(DataPageSpec('added', []));
    final s2 = PageSettings(await _prefs({'page_v1': s1.toJson()}), _pageJson1);
    expect(s2.dataPageSpecs.length, 2);
    expect(s2.dataPageSpecs.last.name, 'added');
  });
}
