// Copyright Jody M Sankey 2023
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:convert';

import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:test/test.dart';

void main() {
  test('route template adds left boxes without changing Navigation or right cell slots', () {
    final original = PageTemplate.navigation.createPage();
    expect(original.windCells!.length, 8);
    expect(original.windLeftRows, isNull);
    final route = PageTemplate.routeNavigation.createPage();
    final restored = DataPageSpec.fromJson(json.decode(json.encode(route.toJson())));
    expect(restored.windLeftRows, 6);
    expect(restored.windCells!.length, 10);
    expect(restored.windCells![0].element, 'routeName');
    expect(restored.windCells![4].element, 'speedOverGround');
    expect(restored.windCells![8].element, 'waypointTime');
    final reduced = DataPageSpec('Four', [], layout: 'windReadouts', windCells: restored.windCells);
    expect(reduced.windCells!.length, 10);
    expect(reduced.windCells![9].key, restored.windCells![9].key);
    final expanded = DataPageSpec(
      'Six',
      [],
      layout: 'windReadouts',
      windLeftRows: 6,
      windCells: original.windCells,
    );
    expect(expanded.windCells!.length, 10);
    expect(expanded.windCells![4].key, original.windCells![4].key);
    expect(expanded.windCells![8].source, 'unset');
  });

  test(
    'only navigation templates enable overlays; legacy pages migrate and COG choice round trips',
    () {
      for (final template in PageTemplate.values) {
        expect(
          template.createPage().navigation != null,
          [PageTemplate.navigation, PageTemplate.routeNavigation].contains(template),
        );
      }
      final current = PageTemplate.navigation.createPage();
      final legacy = current.toJson()..remove('navigation');
      expect(DataPageSpec.fromJson(legacy).navigation!.showCog, isTrue);
      final off = DataPageSpec(
        'Nav',
        [],
        layout: 'windReadouts',
        windCells: current.windCells,
        navigation: const NavigationSpec(showCog: false),
      );
      final restored = DataPageSpec.fromJson(json.decode(json.encode(off.toJson())));
      expect(restored.navigation!.showCog, isFalse);
      expect(DataPageSpec('Grid', []).toJson().containsKey('navigation'), isFalse);
    },
  );

  test(
    'side readouts survive layout changes and clipboard serialization independently of grid',
    () {
      final grid = DataCellSpec('network', 'heading', 'current', 'mag');
      final spec = DataPageSpec(
        'Side',
        [grid],
        layout: 'windReadouts',
        windCells: [DataCellSpec('network', 'speedThroughWater', 'current', 'knots')],
      );
      expect(spec.windCells!.length, 8);
      final changed = DataPageSpec('Grid', spec.cells, windCells: spec.windCells);
      final restored = DataPageSpec.fromJson(json.decode(json.encode(changed.toJson())));
      expect(restored.layout, 'grid');
      expect(restored.cells.single.element, 'heading');
      expect(restored.windCells!.first.element, 'speedThroughWater');
      expect(restored.windCells!.last.source, 'unset');
      expect(DataPageSpec('Legacy', []).toJson().containsKey('windCells'), isFalse);
    },
  );

  test('round trips wind centre selection for both instrument layouts', () {
    for (final layout in ['wind', 'multiWind']) {
      final spec = DataPageSpec('Wind', [], layout: layout, windCenter: 'trueWindSpeed');
      final restored = DataPageSpec.fromJson(json.decode(json.encode(spec.toJson())));
      expect(restored.windCenter, 'trueWindSpeed');
      expect(restored.layout, layout);
    }
    final legacy = DataPageSpec.fromJson({'name': 'Old', 'cells': []});
    expect(legacy.windCenter, isNull);
    expect(legacy.toJson().containsKey('windCenter'), isFalse);
  });

  test('partial stacked definitions fill the missing slot using safe legacy defaults', () {
    final page = DataPageSpec(
      'Dual',
      [],
      layout: 'multiWind',
      multiCells: const [],
      multiWind: const MultiWindSpec(speedFormat: 'unknown', depthFormat: 'unknown'),
    );
    expect(page.multiCells!.map((cell) => cell.format), ['knots', 'meters']);
    expect(page.multiCells!.map((cell) => cell.element), [
      'speedThroughWater',
      'depthUncalibrated',
    ]);
    expect(DataPageSpec('Legacy', []).toJson().containsKey('multiCells'), isFalse);
  });

  test('should round trip optional MultiWind settings without changing grid cells', () {
    final spec = DataPageSpec(
      'Dual',
      [DataCellSpec('network', 'speedOverGround', 'current', 'knots')],
      layout: 'multiWind',
      multiWind: const MultiWindSpec(
        depthOnTop: true,
        speedFormat: 'metersPerSec',
        depthFormat: 'feet',
        depthWithOffset: true,
      ),
    );
    final restored = DataPageSpec.fromJson(json.decode(json.encode(spec.toJson())));
    expect(restored.layout, 'multiWind');
    expect(restored.multiWind?.toJson(), {
      'depthOnTop': true,
      'speedFormat': 'metersPerSec',
      'depthFormat': 'feet',
      'depthWithOffset': true,
    });
    expect(restored.cells.single.element, 'speedOverGround');
  });

  test('should default partial MultiWind settings and leave old page JSON unchanged', () {
    final partial = MultiWindSpec.fromJson({});
    expect(partial.depthOnTop, false);
    expect(partial.speedFormat, 'knots');
    expect(partial.depthFormat, 'meters');
    expect(partial.depthWithOffset, false);
    final legacy = DataPageSpec.fromJson({'name': 'Old page', 'cells': []});
    expect(legacy.multiWind, isNull);
    expect(legacy.toJson(), {'name': 'Old page', 'layout': 'grid', 'cells': []});
  });

  test('should serialize DerivedDataSpec', () {
    final spec = DerivedDataSpec('derived spec', 'network', 'depth', 'feet', '+', 4.0);
    expect(
      spec.toJson(),
      json.decode("""{
      "name": "${spec.name}",
      "inputSource": "${spec.inputSource}",
      "inputElement": "${spec.inputElement}",
      "inputFormat": "${spec.inputFormat}",
      "operation": "${spec.operation}",
      "operand": ${spec.operand}
    }"""),
    );
  });

  test('should deserialize DerivedDataSpec', () {
    final prototype = DerivedDataSpec('derived spec', 'network', 'depth', 'feet', '+', 4.0);
    final spec = DerivedDataSpec.fromJson({
      'name': prototype.name,
      'inputSource': prototype.inputSource,
      'inputElement': prototype.inputElement,
      'inputFormat': prototype.inputFormat,
      'operation': prototype.operation,
      'operand': prototype.operand,
    });
    expect(spec.name, prototype.name);
    expect(spec.inputSource, prototype.inputSource);
    expect(spec.inputElement, prototype.inputElement);
    expect(spec.inputFormat, prototype.inputFormat);
    expect(spec.operation, prototype.operation);
    expect(spec.operand, prototype.operand);
    expect(spec.key.value, isNot(equals(prototype.key.value)));
  });

  test('should copy DerivedDataSpec key if supplied', () {
    final prototype = DerivedDataSpec('derived spec', 'network', 'depth', 'feet', '+', 4.0);
    final spec1 = DerivedDataSpec(
      prototype.name,
      prototype.inputSource,
      prototype.inputElement,
      prototype.inputFormat,
      prototype.operation,
      prototype.operand,
    );
    expect(spec1.key.value, isNot(equals(prototype.key.value)));
    final spec2 = DerivedDataSpec(
      prototype.name,
      prototype.inputSource,
      prototype.inputElement,
      prototype.inputFormat,
      prototype.operation,
      prototype.operand,
      key: prototype.key,
    );
    expect(spec2.key.value, equals(prototype.key.value));
  });

  test('should serialize DerivedDataPage', () {
    final pageSpec = DataPageSpec('page 1', [
      DataCellSpec('network', 'element 1', 'current', 'feet'),
      DataCellSpec('network', 'element 2', 'history', 'meters', historyInterval: 'fifteenMinutes'),
      DataCellSpec('derived', 'element 3', 'current', 'stoats', name: '3 stoats'),
    ]);
    expect(pageSpec.toJson(), {
      'name': pageSpec.name,
      'layout': 'grid',
      'cells': [
        {'source': 'network', 'element': 'element 1', 'type': 'current', 'format': 'feet'},
        {
          'source': 'network',
          'element': 'element 2',
          'type': 'history',
          'historyInterval': 'fifteenMinutes',
          'format': 'meters',
        },
        {
          'source': 'derived',
          'element': 'element 3',
          'type': 'current',
          'format': 'stoats',
          'name': '3 stoats',
        },
      ],
    });
  });

  test('should deserialize DerivedDataPage', () {
    /// Note one of these has no name and one has a null type as we used to
    /// generate in old code. One also has a missing type which we interpret
    /// as current value.
    final pageSpec = DataPageSpec.fromJson(
      json.decode("""{
      "name": "test page",
      "cells": [
        {
          "source": "network",
          "element": "element 1",
          "type": "current",
          "format": "feet"
        },
        {
          "source": "network",
          "element": "element 2",
          "type": "history",
          "historyInterval": "twoHours",
          "format": "meters",
          "name": null
        },
        {
          "source": "derived",
          "element": "element 3",
          "format": "stoats",
          "name": "3 stoats"
        }
      ]
    }"""),
    );
    expect(pageSpec.name, 'test page');
    // Layout is missing in the json so should default to grid.
    expect(pageSpec.layout, 'grid');
    expect(pageSpec.cells.length, 3);
    expect(pageSpec.cells[0].source, 'network');
    expect(pageSpec.cells[0].element, 'element 1');
    expect(pageSpec.cells[0].type, 'current');
    expect(pageSpec.cells[0].historyInterval, isNull);
    expect(pageSpec.cells[0].format, 'feet');
    expect(pageSpec.cells[0].name, isNull);
    expect(pageSpec.cells[1].source, 'network');
    expect(pageSpec.cells[1].element, 'element 2');
    expect(pageSpec.cells[1].type, 'history');
    expect(pageSpec.cells[1].historyInterval, 'twoHours');
    expect(pageSpec.cells[1].format, 'meters');
    expect(pageSpec.cells[1].name, isNull);
    expect(pageSpec.cells[2].source, 'derived');
    expect(pageSpec.cells[2].element, 'element 3');
    expect(pageSpec.cells[2].type, 'current');
    expect(pageSpec.cells[2].historyInterval, isNull);
    expect(pageSpec.cells[2].format, 'stoats');
    expect(pageSpec.cells[2].name, '3 stoats');
    expect(pageSpec.cells.length, 3);
    expect(pageSpec.cells[0].key, isNot(equals(pageSpec.cells[1].key)));
    expect(pageSpec.cells[1].key, isNot(equals(pageSpec.cells[2].key)));
    expect(pageSpec.cells[2].key, isNot(equals(pageSpec.cells[0].key)));
  });

  test('containCell should only be true for contained cells', () {
    final pageSpec = DataPageSpec('page 1', [
      DataCellSpec('network', 'element 1', 'current', 'feet'),
      DataCellSpec('network', 'element 2', 'history', 'meters', historyInterval: 'twoHours'),
    ]);

    expect(pageSpec.containsCell(pageSpec.key), false);
    expect(pageSpec.containsCell(pageSpec.cells[0].key), true);
    expect(pageSpec.containsCell(pageSpec.cells[1].key), true);
  });

  test('should be able to update valid cell', () {
    final pageSpec = DataPageSpec('page 1', [
      DataCellSpec('network', 'element 1', 'current', 'feet'),
      DataCellSpec('network', 'element 2', 'history', 'meters', historyInterval: 'twoHours'),
    ]);
    final updatedCell = DataCellSpec(
      'local',
      'updated 2',
      'history',
      'meters',
      historyInterval: 'twoHours',
      key: pageSpec.cells[1].key,
    );
    pageSpec.updateCell(updatedCell);
    expect(pageSpec.containsCell(updatedCell.key), true);
    expect(pageSpec.cells[1].source, 'local');
    expect(pageSpec.cells[1].element, 'updated 2');
    expect(pageSpec.cells[1].format, 'meters');
  });

  test('should fail to update invalid cell', () {
    final pageSpec = DataPageSpec('page 1', [
      DataCellSpec('network', 'element 1', 'current', 'feet'),
      DataCellSpec('network', 'element 2', 'history', 'meters', historyInterval: 'twoHours'),
    ]);
    // Note this gets a new key rather than a key that matches an existing cell.
    final updatedCell = DataCellSpec(
      'local',
      'updated 2',
      'history',
      'meters',
      historyInterval: 'twoHours',
    );
    pageSpec.updateCell(updatedCell);
    expect(pageSpec.containsCell(updatedCell.key), false);
  });

  test('should serialize AlarmSpec', () {
    final spec = AlarmSpec(
      'network',
      'depth',
      'caution',
      'feet',
      averagingInterval: 'oneMinute',
      min: 5.0,
      max: 50.0,
      sound: 'beep',
    );
    expect(spec.toJson(), {
      'source': 'network',
      'element': 'depth',
      'type': 'caution',
      'format': 'feet',
      'averagingInterval': 'oneMinute',
      'min': 5.0,
      'max': 50.0,
      'sound': 'beep',
    });
  });

  test('should serialize AlarmSpec without optional fields', () {
    final spec = AlarmSpec('network', 'depth', 'caution', 'feet', min: 5.0);
    expect(spec.toJson(), {
      'source': 'network',
      'element': 'depth',
      'type': 'caution',
      'format': 'feet',
      'min': 5.0,
    });
  });

  test('should deserialize AlarmSpec', () {
    final spec = AlarmSpec.fromJson({
      'source': 'network',
      'element': 'depth',
      'type': 'caution',
      'format': 'feet',
      'averagingInterval': 'oneMinute',
      'min': 5.0,
      'max': 50.0,
      'sound': 'beep',
    });
    expect(spec.source, 'network');
    expect(spec.element, 'depth');
    expect(spec.type, 'caution');
    expect(spec.format, 'feet');
    expect(spec.averagingInterval, 'oneMinute');
    expect(spec.min, 5.0);
    expect(spec.max, 50.0);
    expect(spec.sound, 'beep');
  });

  test('should notify on cell update', () {
    final pageSpec = DataPageSpec('page 1', [
      DataCellSpec('network', 'element 1', 'current', 'feet'),
      DataCellSpec('network', 'element 2', 'history', 'meters', historyInterval: 'twoHours'),
    ]);
    int eventCount = 0;
    pageSpec.addListener(() => eventCount++);

    final updatedCell = DataCellSpec(
      'local',
      'updated 2',
      'history',
      'meters',
      historyInterval: 'twoHours',
      key: pageSpec.cells[1].key,
    );
    pageSpec.updateCell(updatedCell);
    expect(eventCount, 1);
  });
}
