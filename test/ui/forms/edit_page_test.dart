// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:nmea_dashboard/ui/forms/edit_page.dart';

import '../utils.dart';

DataCellSpec _makeCell() => DataCellSpec('network', 'speedOverGround', 'current', 'knots');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('EditPagePage', () {
    Future<void> pumpForm(
      WidgetTester tester,
      DataPageSpec? spec, {
      CreatePageSpecFunction? onCreate,
      TestNavObserver? observer,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: [?observer],
          home: EditPagePage(pageSpec: spec, onCreate: onCreate ?? (_) {}),
        ),
      );
      await tester.pump();
    }

    testWidgets('six left readouts save and clipboard paste retains hidden cells', (tester) async {
      final original = PageTemplate.routeNavigation.createPage();
      DataPageSpec? saved;
      await pumpForm(tester, original, onCreate: (value) => saved = value);
      final field = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Four').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved!.windLeftRows, isNull);
      expect(saved!.windCells!.length, 10);
      expect(saved!.windCells![8].key, original.windCells![8].key);
      await tester.pumpWidget(const SizedBox());
      await pumpForm(tester, saved, onCreate: (value) => saved = value);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Six').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      final restored = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!))!;
      expect(restored.windLeftRows, 6);
      expect(restored.windCells![4].element, 'speedOverGround');
      expect(restored.windCells![8].element, 'waypointTime');
    });

    testWidgets('saves waypoint caption and selectable cross-track bar per page', (tester) async {
      DataPageSpec? saved;
      await pumpForm(
        tester,
        DataPageSpec('Wind', [], layout: 'wind'),
        onCreate: (value) => saved = value,
      );
      final scrollable = find
          .descendant(of: find.byType(ListView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.text('Show waypoint name:'),
        150,
        scrollable: scrollable,
      );
      await tester.tap(find.byType(Switch));
      await tester.scrollUntilVisible(find.text('Bottom bar:'), 150, scrollable: scrollable);
      await tester.tap(find.byType(DropdownButtonFormField<String>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cross-track error').last);
      await tester.pumpAndSettle();
      final scale = find.byType(DropdownButtonFormField<double>);
      await tester.scrollUntilVisible(scale, 150, scrollable: scrollable);
      await tester.tap(scale);
      await tester.pumpAndSettle();
      await tester.tap(find.text('100 m').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      final restored = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!))!;
      expect(restored.showWaypointName, isTrue);
      expect(restored.windBar, 'crossTrack');
      expect(restored.crossTrackScaleMeters, 100);
    });

    testWidgets('page edits retain customized stacked readings', (tester) async {
      final cells = [
        DataCellSpec('network', 'speedOverGround', 'current', 'knots'),
        DataCellSpec('network', 'heading', 'current', 'degreesTrue'),
      ];
      DataPageSpec? saved;
      await pumpForm(
        tester,
        DataPageSpec('Dual', [], layout: 'multiWind', multiCells: cells),
        onCreate: (value) => saved = value,
      );
      expect(find.text('First reading'), findsOneWidget);
      expect(find.text('Boat speed units:'), findsNothing);
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved!.multiCells!.first.key, cells.first.key);
      expect(saved!.multiCells!.last.element, 'heading');
    });

    testWidgets('wind damping changes only on Save and keeps the page identity', (tester) async {
      final original = DataPageSpec('Wind', [], layout: 'wind', windDampingSeconds: 5);
      DataPageSpec? saved;
      await pumpForm(tester, original, onCreate: (value) => saved = value);
      final field = find.byType(DropdownButtonFormField<WindDamping>);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Light (2 s)').last);
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(original.windDampingSeconds, 5);
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved!.windDampingSeconds, 2);
      expect(saved!.key, original.key);
    });

    testWidgets('grid pages do not expose wind damping', (tester) async {
      await pumpForm(tester, DataPageSpec('Grid', [_makeCell()]));
      expect(find.byType(DropdownButtonFormField<WindDamping>), findsNothing);
    });

    testWidgets('selects and saves true wind centre value', (tester) async {
      DataPageSpec? saved;
      await pumpForm(
        tester,
        DataPageSpec('Wind', [], layout: 'wind'),
        onCreate: (value) => saved = value,
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('True wind speed (TWS)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved?.windCenter, 'trueWindSpeed');
      final restored = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!));
      expect(restored?.windCenter, 'trueWindSpeed');
    });

    testWidgets('Navigation COG toggle saves and other templates have no toggle', (tester) async {
      DataPageSpec? saved;
      await pumpForm(
        tester,
        PageTemplate.navigation.createPage(),
        onCreate: (value) => saved = value,
      );
      expect(find.text('Show COG marker:'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pump();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved!.navigation!.showCog, isFalse);
      final restored = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!));
      expect(restored!.navigation!.showCog, isFalse);
      await tester.pumpWidget(const SizedBox());
      await pumpForm(tester, PageTemplate.sailing.createPage());
      expect(find.text('Show COG marker:'), findsNothing);
    });

    testWidgets('shows title', (tester) async {
      await pumpForm(tester, null);
      expect(find.text('Edit page'), findsOneWidget);
    });

    testWidgets('shows default cell count for new page', (tester) async {
      await pumpForm(tester, null);
      expect(find.text('8'), findsOneWidget);
    });

    testWidgets('shows existing spec values', (tester) async {
      final spec = DataPageSpec('MyPage', List.generate(5, (_) => _makeCell()));
      await pumpForm(tester, spec);
      expect(find.text('MyPage'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
    });

    testWidgets('selects and saves Wind layout without losing grid cells', (tester) async {
      final cell = _makeCell();
      final spec = DataPageSpec('Wind page', [cell]);
      DataPageSpec? saved;
      await pumpForm(tester, spec, onCreate: (value) => saved = value);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wind').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved?.layout, 'wind');
      expect(saved?.key, spec.key);
      expect(saved?.cells.single.key, cell.key);
      final restored = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!));
      expect(restored?.layout, 'wind');
      expect(restored?.cells.single.element, cell.element);
    });

    testWidgets('saves dual layout options and retains cells when changed back to Grid', (
      tester,
    ) async {
      final cell = _makeCell();
      DataPageSpec? saved;
      await pumpForm(tester, DataPageSpec('Dual', [cell]), onCreate: (value) => saved = value);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speed/depth + Wind').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<bool>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Depth').last);
      await tester.pumpAndSettle();
      final depthUnits = find.byType(DropdownButtonFormField<String>).at(2);
      await tester.ensureVisible(depthUnits);
      await tester.tap(depthUnits);
      await tester.pumpAndSettle();
      await tester.tap(find.text('feet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved?.layout, 'multiWind');
      expect(saved?.multiWind?.depthOnTop, true);
      expect(saved?.multiWind?.depthFormat, 'feet');
      expect(saved?.cells.single.key, cell.key);

      final copied = PageSettings.pageFromClipboard(PageSettings.pageToClipboard(saved!))!;
      expect(copied.multiWind?.depthOnTop, true);
      await tester.pumpWidget(const SizedBox());
      await pumpForm(tester, copied, onCreate: (value) => saved = value);
      await tester.tap(find.byType(DropdownButtonFormField<String>).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grid').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(saved?.layout, 'grid');
      expect(saved?.cells.single.element, cell.element);
      expect(saved?.multiWind?.depthOnTop, true);
    });

    testWidgets('fails to save when name is empty', (tester) async {
      await pumpForm(tester, null);
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(find.text('Name must not be empty'), findsOneWidget);
    });

    testWidgets('fails to save when cell count is zero', (tester) async {
      final spec = DataPageSpec('MyPage', [_makeCell()]);
      await pumpForm(tester, spec);
      await tester.enterText(find.byType(TextFormField).at(1), '0');
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      // Note: error message says "Port" — copy-paste bug from another form.
      expect(find.text('Count must be between 1 and 65'), findsOneWidget);
    });

    testWidgets('fails to save when cell count exceeds maximum', (tester) async {
      final spec = DataPageSpec('MyPage', [_makeCell()]);
      await pumpForm(tester, spec);
      await tester.enterText(find.byType(TextFormField).at(1), '65');
      await tester.tap(find.text('SAVE'));
      await tester.pump();
      expect(find.text('Count must be between 1 and 65'), findsOneWidget);
    });

    testWidgets('SAVE calls onCreate and pops navigator', (tester) async {
      final spec = DataPageSpec('MyPage', [_makeCell()]);
      final observer = TestNavObserver();
      DataPageSpec? createdSpec;
      await pumpForm(tester, spec, onCreate: (s) => createdSpec = s, observer: observer);

      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(observer.popCount, 1);
      expect(createdSpec?.name, 'MyPage');
    });

    testWidgets('SAVE preserves original key', (tester) async {
      final spec = DataPageSpec('MyPage', [_makeCell()]);
      final originalKey = spec.key;
      DataPageSpec? createdSpec;
      await pumpForm(tester, spec, onCreate: (s) => createdSpec = s);

      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(createdSpec?.key, originalKey);
    });

    testWidgets('SAVE truncates cells when size is reduced', (tester) async {
      final cells = List.generate(5, (_) => _makeCell());
      final spec = DataPageSpec('MyPage', cells);
      DataPageSpec? createdSpec;
      await pumpForm(tester, spec, onCreate: (s) => createdSpec = s);

      await tester.enterText(find.byType(TextFormField).at(1), '3');
      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(createdSpec?.cells.length, 3);
      for (int i = 0; i < 3; i++) {
        expect(createdSpec?.cells[i].key, cells[i].key);
      }
    });

    testWidgets('SAVE appends new cells when size is increased', (tester) async {
      final cells = List.generate(3, (_) => _makeCell());
      final spec = DataPageSpec('MyPage', cells);
      DataPageSpec? createdSpec;
      await pumpForm(tester, spec, onCreate: (s) => createdSpec = s);

      await tester.enterText(find.byType(TextFormField).at(1), '5');
      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(createdSpec?.cells.length, 5);
      for (int i = 0; i < 3; i++) {
        expect(createdSpec?.cells[i].key, cells[i].key);
      }
    });

    Future<void> tapAndSettle(WidgetTester tester, IconData icon) async {
      await tester.tap(find.byIcon(icon));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('copy copies the current unsaved form contents', (tester) async {
      String? copied;
      mockClipboard(tester, onSet: (text) => copied = text);
      await pumpForm(tester, DataPageSpec('MyPage', List.generate(3, (_) => _makeCell())));

      await tester.enterText(find.byType(TextFormField).at(0), 'Renamed');
      await tester.enterText(find.byType(TextFormField).at(1), '2');
      await tapAndSettle(tester, Icons.copy_all_outlined);

      expect(find.text('Page definition copied to clipboard'), findsOneWidget);
      final decoded = json.decode(copied!);
      expect(decoded['kind'], 'page');
      expect(decoded['data']['name'], 'Renamed');
      expect(decoded['data']['cells'].length, 2);
      expect(decoded['data']['cells'][0]['element'], 'speedOverGround');
    });

    testWidgets('copy of an incomplete form shows snackbar', (tester) async {
      String? copied;
      mockClipboard(tester, onSet: (text) => copied = text);
      await pumpForm(tester, null);

      await tapAndSettle(tester, Icons.copy_all_outlined);

      expect(find.text('Complete the page definition before copying'), findsOneWidget);
      expect(copied, isNull);
    });

    testWidgets('paste with a cell definition shows snackbar', (tester) async {
      mockClipboard(tester, text: PageSettings.cellToClipboard(_makeCell()));
      await pumpForm(tester, null);

      await tapAndSettle(tester, Icons.content_paste_outlined);

      expect(
        find.text('Clipboard contains a cell definition, not a page definition'),
        findsOneWidget,
      );
    });

    testWidgets('paste updates fields immediately and SAVE uses pasted cells', (tester) async {
      final pasted = DataPageSpec('Pasted', [
        DataCellSpec('local', 'localTime', 'current', 'hms'),
        _makeCell(),
        _makeCell(),
      ]);
      mockClipboard(tester, text: PageSettings.pageToClipboard(pasted));
      final spec = DataPageSpec('MyPage', [_makeCell()]);
      DataPageSpec? createdSpec;
      await pumpForm(tester, spec, onCreate: (s) => createdSpec = s);

      await tapAndSettle(tester, Icons.content_paste_outlined);

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Pasted a page definition from clipboard'), findsOneWidget);
      expect(find.text('Pasted'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(createdSpec, isNull);

      await tester.enterText(find.byType(TextFormField).at(1), '2');
      await tester.tap(find.text('SAVE'));
      await tester.pump();

      expect(createdSpec?.key, spec.key);
      expect(createdSpec?.name, 'Pasted');
      expect(createdSpec?.cells.length, 2);
      expect(createdSpec?.cells[0].element, 'localTime');
    });
  });
}
