// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:io';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/log_set.dart';
import 'package:nmea_dashboard/state/pilot_simulation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:nmea_dashboard/state/alarms.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/state/data_element_history.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/parsing/common.dart';
import 'package:nmea_dashboard/state/settings/alarm.dart';
import 'package:nmea_dashboard/state/settings/derived_data.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:nmea_dashboard/state/settings/format.dart';
import 'package:nmea_dashboard/ui/pages/data_table.dart';
import 'package:nmea_dashboard/ui/forms/edit_cell.dart';
import 'package:nmea_dashboard/ui/cells/text_cell.dart';
import 'package:nmea_dashboard/ui/instruments/speed_depth.dart';
import 'package:nmea_dashboard/ui/instruments/wind.dart';
import 'package:nmea_dashboard/ui/instruments/pilot_panel.dart';
import 'package:nmea_dashboard/ui/theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestConnectivity extends ConnectivityPlatform {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [ConnectivityResult.wifi];
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => const Stream.empty();
}

// A silent warning alarm so the warning dialog never tries to play audio.
Alarm _warning() {
  return Alarm(
    source: Source.network,
    elementName: Property.depthWithOffset.shortName,
    property: Property.depthWithOffset,
    level: AlarmLevel.warning,
    formatter: numericFormattersFor(Dimension.depth)['feet']!,
    min: 10.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DataTablePage warning dialog', () {
    late AlarmManager manager;
    late AlarmSettings alarmSettings;
    late UiSettings uiSettings;
    late DataSet dataSet;
    late DataPageSpec pageSpec;
    late PageSettings pageSettings;
    late NetworkSettings networkSettings;
    late FormatPreferences formatPreferences;

    Future<void> setUpWith(WidgetTester tester, Map<String, Object> initialPrefs) async {
      final originalConnectivity = ConnectivityPlatform.instance;
      ConnectivityPlatform.instance = _TestConnectivity();
      addTearDown(() {
        ConnectivityPlatform.instance = originalConnectivity;
      });
      SharedPreferences.setMockInitialValues(initialPrefs);
      // DataSet and HistoryManagerImpl start periodic timers in their constructors.
      // Build them in the real async zone so those timers are not flagged as pending
      // by the fake-async timer check when the widget test tears down.
      await tester.runAsync(() async {
        final prefs = await SharedPreferences.getInstance();
        manager = AlarmManager();
        alarmSettings = AlarmSettings(prefs);
        uiSettings = UiSettings(prefs);
        formatPreferences = FormatPreferences(prefs);
        networkSettings = NetworkSettings(prefs);
        dataSet = DataSet(
          NetworkSettings(prefs),
          DerivedDataSettings(prefs),
          alarmSettings,
          HistoryManagerImpl(prefs),
          manager,
        );
        // A single cell avoids the empty-grid divide-by-zero in column layout.
        pageSpec = DataPageSpec('Test page', [
          DataCellSpec('network', 'speedOverGround', 'current', 'knots'),
        ]);
        pageSettings = PageSettings(
          prefs,
          '[{"name":"Test page","cells":[{"source":"network","element":"speedOverGround",'
          '"type":"current","format":"knots"}]}]',
        );
      });
    }

    Future<void> pumpPage(WidgetTester tester, {bool ignoreOverflow = true}) async {
      // DropdownButtonFormField and the dialog can overflow the narrow test surface,
      // which raises layout assertions we don't care about here.
      final originalOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (ignoreOverflow &&
            details.exception is FlutterError &&
            details.exception.toString().contains('overflowed')) {
          return;
        }
        originalOnError?.call(details);
      };
      addTearDown(() => FlutterError.onError = originalOnError);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<FormatPreferences>.value(value: formatPreferences),
            ChangeNotifierProvider<DataSet>.value(value: dataSet),
            ChangeNotifierProvider<UiSettings>.value(value: uiSettings),
            ChangeNotifierProvider<NetworkSettings>.value(value: networkSettings),
            ChangeNotifierProvider<DataPageSpec>.value(value: pageSpec),
            ChangeNotifierProvider<PageSettings>.value(value: pageSettings),
            ChangeNotifierProvider<AlarmSettings>.value(value: alarmSettings),
            Provider<AlarmManager>.value(value: manager),
            ChangeNotifierProvider<LogSet>(create: (_) => LogSet()),
            Provider<PackageInfo>.value(
              value: PackageInfo(
                appName: 'NMEA Dashboard',
                packageName: 'com.jsankey.nmea_dashboard',
                version: '0.5.3',
                buildNumber: '32',
              ),
            ),
          ],
          child: MaterialApp(
            home: PilotPanelHost(
              panel: dataSet.pilotPanel,
              simulation: dataSet.pilotSimulation,
              child: const DataTablePage(),
            ),
          ),
        ),
      );
      // Build, then let the post-frame callback open the dialog and its entrance
      // animation finish. Avoid pumpAndSettle so the DataSet's real network retry
      // timer is never advanced and left pending at teardown.
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('Pilot panel shares simulation and never replaces received data', (tester) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec('Pilot', [], layout: 'pilot');
      final live = dataSet.find(Source.network, Property.pilotSteeringMode.name)!;
      await tester.runAsync(() async {
        live.updateValue(
          BoundValue<SingleValue<String>>(
            Source.network,
            Property.pilotSteeringMode,
            const SingleValue('Heading control'),
          ),
        );
      });
      await pumpPage(tester);
      await tester.tap(find.byTooltip('Pilot panel'));
      await tester.pumpAndSettle();
      final simulation = dataSet.pilotSimulation;
      simulation.start();
      simulation.unlock();
      simulation.setAutoConfirm(false);
      simulation.requestMode(SimulatedPilotMode.auto);
      simulation.confirm(simulation.pending!.id);
      await tester.pump();
      expect((live.value as SingleValue<String>).data, 'Heading control');
      await tester.tap(find.byTooltip('Close Pilot panel'));
      await tester.pumpAndSettle();
      expect(simulation.mode, SimulatedPilotMode.auto);
      expect(find.text('Status • simulated pilot'), findsOneWidget);
      simulation.stop();
      await tester.pump();
      expect(find.text('Heading control'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      live.invalidateValue();
      dataSet.dispose();
    });

    testWidgets('Pilot page displays received status and clears unavailable target', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec('Pilot', [], layout: 'pilot');
      void text(Property property, String value) {
        dataSet
            .find(Source.network, property.name)!
            .updateValue(
              BoundValue<SingleValue<String>>(Source.network, property, SingleValue(value)),
            );
      }

      text(Property.pilotSteeringMode, 'Track control');
      text(Property.pilotHeadingReference, 'M');
      dataSet
          .find(Source.network, Property.pilotHeadingToSteer.name)!
          .updateValue(boundSingleValue(180.0, Property.pilotHeadingToSteer));
      await pumpPage(tester);
      expect(find.text('Track control'), findsOneWidget);
      expect(find.text('180°'), findsOneWidget);
      expect(find.text('°M'), findsOneWidget);
      expect(find.text('Status only • No steering commands'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
      text(Property.pilotHeadingReference, '');
      text(Property.pilotSteeringMode, '');
      await tester.pump();
      expect(find.text('180°'), findsNothing);
      expect(find.text('Track control'), findsNothing);
      text(Property.waypointArrival, 'Yes');
      await tester.pump();
      expect(find.text('Arrival circle: Yes'), findsOneWidget);
      text(Property.navigationTerminated, 'Yes');
      await tester.pump();
      expect(find.text('Arrival circle: --'), findsOneWidget);
      expect(find.text('Navigation ended: Yes'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      for (final property in [
        Property.pilotSteeringMode,
        Property.pilotHeadingReference,
        Property.pilotHeadingToSteer,
        Property.waypointArrival,
        Property.navigationTerminated,
      ]) {
        dataSet.find(Source.network, property.name)!.invalidateValue();
      }
      dataSet.dispose();
    });

    testWidgets('Debug Log starts/stops capture and shows recording on the instrument page', (
      tester,
    ) async {
      await setUpWith(tester, {});
      late Directory folder;
      await tester.runAsync(() async {
        folder = await Directory.systemTemp.createTemp('nmea-capture-ui-');
      });
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(DeviceServices.channel, (
        call,
      ) async {
        if (call.method == 'captureDirectory') {
          return folder.path;
        }
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          DeviceServices.channel,
          null,
        ),
      );
      await pumpPage(tester);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Debug Log'),
        100,
        scrollable: find
            .descendant(of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first,
      );
      await tester.tap(find.text('Debug Log'));
      await tester.pumpAndSettle();
      expect(find.text('Capture NMEA data'), findsOneWidget);
      Future<void> finishCaptureIO() async {
        for (int i = 0; i < 500 && dataSet.capture.busy; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
          await tester.pump();
        }
        expect(dataSet.capture.busy, isFalse, reason: dataSet.capture.status);
      }

      await tester.tap(find.byType(Switch));
      await tester.pump();
      await finishCaptureIO();
      expect(dataSet.capture.active, isTrue);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('NMEA capture is recording'), findsOneWidget);
      await tester.tap(find.byTooltip('NMEA capture is recording'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pump();
      await finishCaptureIO();
      expect(dataSet.capture.active, isFalse);
      expect(await tester.runAsync(() => dataSet.capture.recordings()), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
      await tester.runAsync(() async {
        await folder.delete(recursive: true);
      });
    });

    testWidgets('menu scrolls the final item fully above the bottom inset', (tester) async {
      await setUpWith(tester, {});
      tester.view.physicalSize = const Size(800, 400);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 20, bottom: 24);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      await pumpPage(tester, ignoreOverflow: false);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      final last = find.text('Help & License');
      final scroll = find
          .descendant(of: find.byType(Drawer), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(last, 150, scrollable: scroll);
      await tester.pumpAndSettle();
      expect(last.hitTestable(), findsOneWidget);
      expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(376));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets('wind caption and XTE bar track active data and clear on cancellation', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec(
        'Navigation',
        [],
        layout: 'wind',
        showWaypointName: true,
        windBar: 'crossTrack',
      );
      await pumpPage(tester, ignoreOverflow: false);
      final name = dataSet.find(Source.network, Property.waypointName.name)!;
      final active = dataSet.find(Source.network, Property.activeWaypoint.name)!;
      final range = dataSet.find(Source.network, Property.waypointRange.name)!;
      final xte = dataSet.find(Source.network, Property.crossTrackError.name)!;
      await tester.runAsync(() async {
        active.updateValue(
          BoundValue<SingleValue<int>>(
            Source.network,
            Property.activeWaypoint,
            const SingleValue(1),
          ),
        );
        range.updateValue(boundSingleValue(500.0, Property.waypointRange));
        xte.updateValue(boundSingleValue(20.0, Property.crossTrackError));
        name.updateValue(
          BoundValue<SingleValue<String>>(
            Source.network,
            Property.waypointName,
            const SingleValue('Wingfield Enter'),
          ),
        );
      });
      await tester.pump();
      expect(find.text('WPT: Wingfield Enter'), findsOneWidget);
      expect(find.textContaining('C: COG'), findsNothing);
      expect(find.textContaining('XTE 20.0 m'), findsOneWidget);
      await tester.runAsync(() async {
        active.updateValue(
          BoundValue<SingleValue<int>>(
            Source.network,
            Property.activeWaypoint,
            const SingleValue(0),
          ),
        );
      });
      await tester.pump();
      expect(find.text('WPT: --'), findsOneWidget);
      expect(find.text('XTE: no active waypoint'), findsOneWidget);
      await tester.runAsync(() async {
        for (final element in [name, active, range, xte]) {
          element.invalidateValue();
        }
      });
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        dataSet.dispose();
      });
    });

    testWidgets('either stacked reading can swap positions through the existing editor', (
      tester,
    ) async {
      await setUpWith(tester, {});
      Future<void> showSwap() async {
        await tester.scrollUntilVisible(
          find.text('Swap top and bottom'),
          150,
          scrollable: find
              .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
      }

      for (final depthOnTop in [false, true]) {
        pageSpec = DataPageSpec(
          'Dual',
          [],
          layout: 'multiWind',
          windCenter: 'trueWindSpeed',
          multiWind: MultiWindSpec(depthOnTop: depthOnTop),
        );
        pageSettings.setPage(pageSpec);
        await pumpPage(tester);
        await tester.longPress(find.byKey(const ValueKey('depthReadout')));
        await tester.pumpAndSettle();
        await showSwap();
        expect(find.text('Swap top and bottom'), findsOneWidget);
        final swapButton = find.ancestor(
          of: find.text('Swap top and bottom'),
          matching: find.byType(OutlinedButton),
        );
        final saveButton = find.ancestor(
          of: find.text('SAVE'),
          matching: find.byType(ElevatedButton),
        );
        expect(swapButton, findsOneWidget);
        expect(find.ancestor(of: swapButton, matching: find.byType(ListView)), findsOneWidget);
        expect(find.ancestor(of: saveButton, matching: find.byType(ListView)), findsNothing);
        expect(find.byIcon(Icons.swap_vert), findsOneWidget);
        expect(
          tester.getTopLeft(saveButton).dy - tester.getBottomLeft(swapButton).dy,
          greaterThanOrEqualTo(12),
        );
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(pageSpec.multiCells, isNull);
        await tester.longPress(find.byKey(const ValueKey('speedReadout')));
        await tester.pumpAndSettle();
        await showSwap();
        await tester.tap(find.text('Swap top and bottom'));
        await tester.pumpAndSettle();
        expect(find.text('Edit cell'), findsNothing);
        expect(pageSpec.multiCells!.first.element, 'depthUncalibrated');
        final speedY = tester.getTopLeft(find.text('STW')).dy;
        final depthY = tester.getTopLeft(find.text('XDR Depth')).dy;
        expect(speedY < depthY, depthOnTop);
        expect(pageSpec.windCenter, 'trueWindSpeed');
        // The next long press uses the generic cell editor after customization.
        await tester.longPress(find.text('XDR Depth'));
        await tester.pumpAndSettle();
        await showSwap();
        await tester.tap(find.text('Swap top and bottom'));
        await tester.pumpAndSettle();
        expect(pageSpec.multiCells!.first.element, 'speedThroughWater');
        expect(
          tester.getTopLeft(find.text('STW')).dy < tester.getTopLeft(find.text('XDR Depth')).dy,
          !depthOnTop,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }
      dataSet.dispose();
    });

    testWidgets('stacked readings edit through the existing selector and save independently', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec('Dual', [], layout: 'multiWind');
      pageSettings.setPage(pageSpec);
      await pumpPage(tester);
      await tester.longPress(find.byKey(const ValueKey('speedReadout')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit cell'), findsOneWidget);
      expect(pageSpec.multiCells, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(pageSpec.multiCells, isNull);
      await tester.longPress(find.byKey(const ValueKey('depthReadout')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditCellPage>(find.byType(EditCellPage)).spec.element,
        'depthUncalibrated',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(pageSpec.multiCells, isNull);
      await tester.longPress(find.byKey(const ValueKey('speedReadout')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Speed through water'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speed over ground').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('SAVE'));
      await tester.pumpAndSettle();
      expect(pageSpec.multiCells!.first.element, 'speedOverGround');
      expect(pageSpec.multiCells!.last.element, 'depthUncalibrated');
      expect(find.text('SOG'), findsOneWidget);
      await tester.longPress(find.text('SOG'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(EditCellPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        dataSet.dispose();
      });
    });

    testWidgets('long pressing any wind layout opens the existing page editor', (tester) async {
      await setUpWith(tester, {});
      for (final layout in ['wind', 'multiWind', 'windReadouts']) {
        pageSpec = DataPageSpec('Wind', [], layout: layout, windDampingSeconds: 5);
        await pumpPage(tester);
        expect(
          tester.widget<DampedWindInstrument>(find.byType(DampedWindInstrument)).response,
          const Duration(seconds: 5),
        );
        await tester.longPress(find.byType(WindInstrument));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Edit page'), findsOneWidget);
        final field = find.byType(DropdownButtonFormField<WindDamping>);
        await tester.scrollUntilVisible(
          field,
          200,
          scrollable: find
              .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
              .first,
        );
        expect(field, findsOneWidget);
        await tester.pageBack();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(WindInstrument), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
      await tester.runAsync(() async {
        dataSet.dispose();
      });
    });

    testWidgets('shows the dialog when an unacknowledged warning is present', (tester) async {
      await setUpWith(tester, {});
      manager.setAlarm(_warning());
      await pumpPage(tester);
      expect(find.text('Warning'), findsOneWidget);
    });

    testWidgets(
      'Navigation gates waypoint activity and COG setting without affecting other layouts',
      (tester) async {
        await setUpWith(tester, {});
        final template = PageTemplate.navigation.createPage();
        pageSpec = template;
        await pumpPage(tester, ignoreOverflow: false);
        Future<void> update(Property property, double value) async {
          await tester.runAsync(() async {
            dataSet
                .find(Source.network, property.name)!
                .updateValue(boundSingleValue(value, property));
          });
          await tester.pump(const Duration(seconds: 1));
        }

        Future<void> active(int value) async {
          await tester.runAsync(() async {
            dataSet
                .find(Source.network, Property.activeWaypoint.name)!
                .updateValue(boundSingleValue(value, Property.activeWaypoint));
          });
          await tester.pump(const Duration(seconds: 1));
        }

        NavigationMarkersPainter? overlay() => tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .whereType<NavigationMarkersPainter>()
            .firstOrNull;

        await update(Property.courseOverGround, 5);
        await update(Property.waypointBearing, 340);
        await update(Property.waypointRange, 1000);
        await active(1);
        expect(overlay(), isNull); // No heading: do not mix true bearings with a bow-relative dial.
        expect(find.text('Navigation markers: true heading unavailable'), findsOneWidget);
        await update(Property.heading, 355);
        expect(overlay()!.cogAngle, 10);
        expect(overlay()!.waypointAngle, -15);

        await active(0); // Explicit stop must hide the marker despite cached bearing/range.
        expect(overlay()!.cogAngle, 10);
        expect(overlay()!.waypointAngle, isNull);
        await active(1);
        dataSet.find(Source.network, Property.activeWaypoint.name)!.invalidateValue();
        await tester.pump();
        expect(overlay()!.waypointAngle, isNull);
        await active(1);
        dataSet.find(Source.network, Property.waypointRange.name)!.invalidateValue();
        await tester.pump();
        expect(overlay()!.waypointAngle, isNull);
        await update(Property.waypointRange, 1000);
        dataSet.find(Source.network, Property.courseOverGround.name)!.invalidateValue();
        await tester.pump();
        expect(overlay()!.cogAngle, isNull);
        expect(overlay()!.waypointAngle, -15);
        await update(Property.courseOverGround, 5);
        dataSet.find(Source.network, Property.heading.name)!.invalidateValue();
        await tester.pump();
        expect(overlay(), isNull);
        await update(Property.heading, 355);

        pageSpec = DataPageSpec(
          'Nav',
          [],
          layout: 'windReadouts',
          windCells: template.windCells,
          navigation: const NavigationSpec(showCog: false),
        );
        await pumpPage(tester, ignoreOverflow: false);
        expect(overlay()!.cogAngle, isNull);
        expect(overlay()!.waypointAngle, -15);
        for (final other in [
          PageTemplate.sailing.createPage(),
          PageTemplate.wind.createPage(),
          PageTemplate.multiWind.createPage(),
        ]) {
          pageSpec = other;
          await pumpPage(tester, ignoreOverflow: false);
          expect(overlay(), isNull);
        }
        for (final property in [
          Property.heading,
          Property.courseOverGround,
          Property.waypointBearing,
          Property.waypointRange,
          Property.activeWaypoint,
        ]) {
          dataSet.find(Source.network, property.name)!.invalidateValue();
        }
        await tester.pumpWidget(const SizedBox());
        dataSet.dispose();
      },
    );

    testWidgets('wind screen labels calculated true wind and automatically prefers stream data', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec('True wind', [], layout: 'wind', windCenter: 'trueWindSpeed');
      await pumpPage(tester);
      await tester.runAsync(() async {
        for (final (property, value) in [
          (Property.apparentWindSpeed, 10.0),
          (Property.apparentWindAngle, 90.0),
          (Property.speedThroughWater, 5.0),
        ]) {
          dataSet
              .find(Source.network, property.name)!
              .updateValue(boundSingleValue(value, property));
        }
      });
      await tester.pump();
      expect(find.byTooltip('Calculated true wind speed'), findsOneWidget);
      expect(find.text('21.7'), findsOneWidget);
      final trueSpeed = dataSet.find(Source.network, Property.trueWindSpeed.name)!;
      await tester.runAsync(() async {
        trueSpeed.updateValue(boundSingleValue(7.0, Property.trueWindSpeed));
      });
      await tester.pump();
      expect(find.text('TRUE WIND'), findsOneWidget);
      expect(find.text('13.6'), findsOneWidget);
      expect(find.byTooltip('Calculated true wind angle'), findsOneWidget);
      trueSpeed.invalidateValue();
      await tester.pump();
      expect(find.byTooltip('Calculated true wind speed'), findsOneWidget);
      dataSet.find(Source.network, Property.speedThroughWater.name)!.invalidateValue();
      await tester.pump();
      expect(find.text('--'), findsOneWidget);
      expect(find.text('TRUE WIND'), findsOneWidget);
      for (final property in [Property.apparentWindSpeed, Property.apparentWindAngle]) {
        dataSet.find(Source.network, property.name)!.invalidateValue();
      }
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets(
      '0183 time-to-waypoint cell calculates, marks its source, and clears on cancellation',
      (tester) async {
        await setUpWith(tester, {'network_port': 0});
        pageSpec = DataPageSpec('Time', [
          DataCellSpec('network', 'waypointTime', 'current', 'hoursMinutes'),
        ]);
        await pumpPage(tester);
        expect(find.byType(UnsupportedCell), findsNothing);
        await tester.runAsync(() async {
          for (final (p, v) in [
            (Property.waypointRange, 1200.0),
            (Property.speedOverGround, 4.0),
            (Property.courseOverGround, 10.0),
            (Property.waypointBearing, 10.0),
          ]) {
            dataSet.find(Source.network, p.name)!.updateValue(boundSingleValue(v, p));
          }
          dataSet
              .find(Source.network, Property.activeWaypoint.name)!
              .updateValue(boundSingleValue(1, Property.activeWaypoint));
        });
        await tester.pump();
        expect(find.text('0:05'), findsOneWidget);
        expect(find.byIcon(Icons.calculate_outlined), findsOneWidget);
        await tester.runAsync(() async {
          dataSet
              .find(Source.network, Property.waypointTime.name)!
              .updateValue(boundSingleValue(120.0, Property.waypointTime));
        });
        await tester.pump();
        expect(find.text('0:02'), findsOneWidget);
        expect(find.byIcon(Icons.calculate_outlined), findsNothing);
        await tester.runAsync(() async {
          dataSet
              .find(Source.network, Property.activeWaypoint.name)!
              .updateValue(boundSingleValue(0, Property.activeWaypoint));
        });
        await tester.pump();
        expect(find.text('-:--'), findsOneWidget);
        for (final p in [
          Property.activeWaypoint,
          Property.waypointRange,
          Property.waypointBearing,
          Property.speedOverGround,
          Property.courseOverGround,
          Property.waypointTime,
        ]) {
          dataSet.find(Source.network, p.name)!.invalidateValue();
        }
        await tester.pumpWidget(const SizedBox());
        dataSet.dispose();
      },
    );

    testWidgets('compact headings are confined to six left boxes and keep cell editing', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = PageTemplate.routeNavigation.createPage();
      pageSettings.setPage(pageSpec);
      await pumpPage(tester, ignoreOverflow: false);
      expect(tester.widget<Text>(find.text('Route')).style!.fontWeight, FontWeight.w600);
      expect(tester.widget<Text>(find.text('SOG')).style!.fontWeight, isNot(FontWeight.w600));
      await tester.longPress(find.text('Route Time'));
      await tester.pumpAndSettle();
      expect(find.text('Edit cell'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      pageSpec = PageTemplate.navigation.createPage();
      await pumpPage(tester, ignoreOverflow: false);
      expect(tester.widget<Text>(find.text('SOG')).style!.fontWeight, isNot(FontWeight.w600));
      pageSpec = PageTemplate.sailing.createPage();
      await pumpPage(tester, ignoreOverflow: false);
      expect(tester.widget<Text>(find.text('STW')).style!.fontWeight, isNot(FontWeight.w600));
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets('side layouts fit landscape and portrait without overflow', (tester) async {
      await setUpWith(tester, {});
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final size in [const Size(1280, 800), const Size(800, 1280), const Size(800, 600)]) {
        tester.view.physicalSize = size;
        for (final template in PageTemplate.values) {
          if (template == PageTemplate.wind || template == PageTemplate.multiWind) {
            continue;
          }
          pageSpec = template.createPage();
          await pumpPage(tester, ignoreOverflow: false);
          expect(tester.takeException(), isNull);
          expect(find.byType(NotFoundCell), findsNothing);
          expect(find.byType(UnsupportedCell), findsNothing);
        }
      }
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets('side readouts use live editable cells and preserve the centre choice', (
      tester,
    ) async {
      await setUpWith(tester, {});
      final template = PageTemplate.sailing.createPage();
      pageSpec = DataPageSpec(
        'Sailing',
        pageSpec.cells,
        layout: 'windReadouts',
        windCells: template.windCells,
        windCenter: 'trueWindSpeed',
      );
      pageSettings.setPage(pageSpec);
      await pumpPage(tester);
      final speed = dataSet.find(Source.network, Property.speedThroughWater.name)!;
      await tester.runAsync(() async {
        speed.updateValue(boundSingleValue(3.0, Property.speedThroughWater));
      });
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('5.8'), findsOneWidget);
      expect(find.text('TRUE WIND'), findsOneWidget);
      await tester.longPress(find.text('5.8'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Edit cell'), findsOneWidget);
      speed.invalidateValue();
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets('Wind layout updates live values, clears invalid data and retains alarms', (
      tester,
    ) async {
      await setUpWith(tester, {});
      pageSpec = DataPageSpec('Wind', pageSpec.cells, layout: 'wind');
      await pumpPage(tester);
      expect(find.bySemanticsLabel(RegExp('.*angle --.*')), findsOneWidget);
      final angle = dataSet.find(Source.network, Property.apparentWindAngle.name)!;
      final speed = dataSet.find(Source.network, Property.apparentWindSpeed.name)!;
      await tester.runAsync(() async {
        angle.updateValue(boundSingleValue(-45.0, Property.apparentWindAngle));
        speed.updateValue(boundSingleValue(10.0, Property.apparentWindSpeed));
      });
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('.*angle 45° P.*')), findsOneWidget);
      expect(find.text('19.4'), findsOneWidget);
      angle.invalidateValue();
      speed.invalidateValue();
      await tester.pump();
      expect(find.bySemanticsLabel(RegExp('.*angle --.*')), findsOneWidget);
      expect(find.text('--'), findsOneWidget);
      manager.setAlarm(_warning());
      await tester.pump();
      await tester.pump();
      expect(find.text('Warning'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets(
      'dual layout uses STW and selected depth basis, clears missing data and retains alarms',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await setUpWith(tester, {});
        pageSpec = DataPageSpec(
          'Dual',
          pageSpec.cells,
          layout: 'multiWind',
          multiWind: const MultiWindSpec(depthOnTop: true, depthFormat: 'feet'),
        );
        final speed = dataSet.find(Source.network, Property.speedThroughWater.name)!;
        final depth = dataSet.find(Source.network, Property.depthUncalibrated.name)!;
        final offsetDepth = dataSet.find(Source.network, Property.depthWithOffset.name)!;
        await tester.runAsync(() async {
          speed.updateValue(boundSingleValue(3.0, Property.speedThroughWater));
          depth.updateValue(boundSingleValue(10.0, Property.depthUncalibrated));
          offsetDepth.updateValue(boundSingleValue(11.0, Property.depthWithOffset));
          dataSet
              .find(Source.network, Property.speedOverGround.name)!
              .updateValue(boundSingleValue(20.0, Property.speedOverGround));
        });
        await pumpPage(tester);
        expect(find.text('5.8'), findsOneWidget);
        expect(find.text('32.8'), findsOneWidget);
        expect(find.text('36.1'), findsNothing);
        expect(find.text('38.9'), findsNothing);
        expect(find.text('ft · below transducer'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('depthReadout'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('speedReadout'))).dy),
        );
        expect(
          tester.getTopLeft(find.byType(StackedSpeedDepthInstrument)).dx,
          lessThan(tester.getTopLeft(find.byType(WindInstrument)).dx),
        );

        pageSpec = DataPageSpec(
          'Dual',
          pageSpec.cells,
          layout: 'multiWind',
          multiWind: const MultiWindSpec(depthFormat: 'feet', depthWithOffset: true),
        );
        await pumpPage(tester);
        expect(find.text('36.1'), findsOneWidget);
        expect(find.text('ft · network offset'), findsOneWidget);
        // The offset property is already calibrated by the decoder; no second
        // offset is added by the layout.
        expect(find.text('39.4'), findsNothing);
        speed.invalidateValue();
        offsetDepth.invalidateValue();
        await tester.pump();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('speedReadout')),
            matching: find.text('--'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('depthReadout')),
            matching: find.text('--'),
          ),
          findsOneWidget,
        );
        if (offsetDepth is! WithAlarms) {
          fail('Depth must retain its existing alarm support');
        }
        offsetDepth.alarmState.set(AlarmLevel.warning);
        await tester.pump();
        final instrument = tester.widget<StackedSpeedDepthInstrument>(
          find.byType(StackedSpeedDepthInstrument),
        );
        expect(
          instrument.depthBackground,
          createThemeData(uiSettings, alarm: AlarmLevel.warning).colorScheme.surface,
        );
        manager.setAlarm(_warning());
        await tester.pump();
        await tester.pump();
        expect(find.text('Warning'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        dataSet.dispose();
      },
    );

    testWidgets('dual layout fits portrait and tolerates unknown saved formats', (tester) async {
      tester.view.physicalSize = const Size(600, 1024);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await setUpWith(tester, {});
      pageSpec = DataPageSpec(
        'Portrait',
        pageSpec.cells,
        layout: 'multiWind',
        multiWind: const MultiWindSpec(speedFormat: 'unknown', depthFormat: 'unknown'),
      );
      await pumpPage(tester);
      expect(find.text('kt · through water'), findsOneWidget);
      expect(find.text('m · below transducer'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(StackedSpeedDepthInstrument)).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(WindInstrument)).dy),
      );
      await tester.pumpWidget(const SizedBox());
      dataSet.dispose();
    });

    testWidgets('tapping silence acknowledges warnings and dismisses the dialog', (tester) async {
      await setUpWith(tester, {});
      manager.setAlarm(_warning());
      await pumpPage(tester);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(manager.unacknowledgedWarnings.isEmpty, isTrue);
      expect(find.text('Warning'), findsNothing);
      // The default option is "one time", which stores no persistent silence.
      expect(uiSettings.alarmSilenceTime, isNull);
    });

    testWidgets('selecting a duration from the dropdown persists it on silence', (tester) async {
      await setUpWith(tester, {});
      manager.setAlarm(_warning());
      await pumpPage(tester);

      // Open the attached dropdown and pick the one hour option. The button itself also
      // contains the (hidden) label text, so target the menu entry with .last.
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Silence for 1 hour').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(uiSettings.alarmSilenceTime, const Duration(hours: 1));
      expect(manager.unacknowledgedWarnings.isEmpty, isTrue);
    });

    testWidgets('selecting disable all notifications disables them and dismisses', (tester) async {
      await setUpWith(tester, {'ui_alarm_silence_seconds': 300});
      manager.setAlarm(_warning());
      await pumpPage(tester);

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Disable all notifications').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(alarmSettings.notificationsEnabled, isFalse);
      expect(manager.notificationsEnabled, isFalse);
      expect(manager.unacknowledgedWarnings.isEmpty, isTrue);
      expect(find.text('Warning'), findsNothing);
      expect(find.byIcon(Icons.notifications_off_outlined), findsOneWidget);
      // The remembered silence duration is left unchanged.
      expect(uiSettings.alarmSilenceTime, const Duration(minutes: 5));
    });

    testWidgets('dialog dismisses when warnings clear while the dropdown is open', (tester) async {
      await setUpWith(tester, {});
      final alarm = _warning();
      manager.setAlarm(alarm);
      await pumpPage(tester);

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNWidgets(4));

      // Clearing the alarm removes the warning once the latch delay has passed.
      manager.clearAlarm(alarm);
      await tester.pump(AlarmManager.latchDelay + const Duration(seconds: 1));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(manager.unacknowledgedWarnings.isEmpty, isTrue);
      expect(find.byWidgetPredicate((w) => w is PopupMenuItem), findsNothing);
      expect(find.text('Warning'), findsNothing);
    });

    testWidgets('does not show the dialog while notifications are disabled', (tester) async {
      await setUpWith(tester, {});
      manager.notificationsEnabled = false;
      manager.setAlarm(_warning());
      await pumpPage(tester);
      expect(find.text('Warning'), findsNothing);
    });

    testWidgets('disabling notifications dismisses an open dialog', (tester) async {
      await setUpWith(tester, {});
      manager.setAlarm(_warning());
      await pumpPage(tester);
      expect(find.text('Warning'), findsOneWidget);

      manager.notificationsEnabled = false;
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Warning'), findsNothing);
    });

    testWidgets('notifications off button is hidden while notifications are enabled', (
      tester,
    ) async {
      await setUpWith(tester, {});
      await pumpPage(tester);
      expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);
    });

    testWidgets('tapping notifications off button re-enables notifications', (tester) async {
      await setUpWith(tester, {'alarm_notifications_enabled': false});
      manager.setAlarm(_warning());
      await pumpPage(tester);
      expect(find.text('Warning'), findsNothing);

      await tester.tap(find.byIcon(Icons.notifications_off_outlined));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(alarmSettings.notificationsEnabled, isTrue);
      expect(find.byIcon(Icons.notifications_off_outlined), findsNothing);
      expect(find.text('Alarm notifications are now enabled.'), findsOneWidget);
      // The warning that was active while disabled is resurfaced.
      expect(find.text('Warning'), findsOneWidget);
    });

    testWidgets('dialog defaults its silence duration from settings', (tester) async {
      // A stored 5 minute silence should pre-select that option, so silencing keeps it.
      await setUpWith(tester, {'ui_alarm_silence_seconds': 300});
      manager.setAlarm(_warning());
      await pumpPage(tester);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(uiSettings.alarmSilenceTime, const Duration(minutes: 5));
      expect(manager.unacknowledgedWarnings.isEmpty, isTrue);
    });
  });

  group('DataTablePage unsupported properties', () {
    late DataSet dataSet;
    late NetworkSettings networkSettings;
    late UiSettings uiSettings;
    late PageSettings pageSettings;
    late AlarmSettings alarmSettings;

    Future<void> pumpPage(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.runAsync(() async {
        final prefs = await SharedPreferences.getInstance();
        alarmSettings = AlarmSettings(prefs);
        dataSet = DataSet(
          NetworkSettings(prefs),
          DerivedDataSettings(prefs),
          alarmSettings,
          HistoryManagerImpl(prefs),
          AlarmManager(),
        );
        // Use separate network settings for the page so changing the protocol does not
        // restart the dataset's network connection.
        networkSettings = NetworkSettings(prefs);
        uiSettings = UiSettings(prefs);
        pageSettings = PageSettings(prefs, '[]');
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DataSet>.value(value: dataSet),
            ChangeNotifierProvider<UiSettings>.value(value: uiSettings),
            ChangeNotifierProvider<NetworkSettings>.value(value: networkSettings),
            ChangeNotifierProvider<DataPageSpec>.value(
              value: DataPageSpec('Test page', [
                DataCellSpec('network', 'battery1Current', 'current', 'amps'),
              ]),
            ),
            ChangeNotifierProvider<PageSettings>.value(value: pageSettings),
            ChangeNotifierProvider<AlarmSettings>.value(value: alarmSettings),
            Provider<AlarmManager>.value(value: AlarmManager()),
          ],
          child: MaterialApp(
            home: PilotPanelHost(
              panel: dataSet.pilotPanel,
              simulation: dataSet.pilotSimulation,
              child: const DataTablePage(),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('shows fixed text only while the standard cannot supply the property', (
      tester,
    ) async {
      await pumpPage(tester);
      expect(find.text('Batt 1'), findsOneWidget);
      expect(find.text('Not available\nfor NMEA0183'), findsOneWidget);
      expect(find.text('--.-'), findsNothing);

      networkSettings.set(protocol: NetworkProtocol.nmea2000raw);
      await tester.pump();
      expect(find.text('Batt 1'), findsOneWidget);
      expect(find.text('--.-'), findsOneWidget);

      networkSettings.set(protocol: NetworkProtocol.nmea0183);
      await tester.pump();
      expect(find.text('Not available\nfor NMEA0183'), findsOneWidget);
      expect(find.text('--.-'), findsNothing);
    });
  });
}
