// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/derived_data.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/ui/cells/current_value_cell.dart';
import 'package:nmea_dashboard/ui/cells/abstract.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils.dart';

void main() {
  // apparentWindSpeed: shortName='AWS', dimension=speed (SingleValue<double> in m/s).
  const source = Source.network;
  const property = Property.apparentWindSpeed;
  const formatName = 'knots';
  final formatter = formattersFor(property.dimension)['knots']! as SimpleSvdFormatter;

  ConsistentDataElement<SingleValue<double>> makeTestElement({double? initialSpeedMs}) {
    // Null staleness: no timer is scheduled, so tests don't leave pending timers.
    final element = ConsistentDataElement<SingleValue<double>>(source, property, null);
    if (initialSpeedMs != null) {
      element.updateValue(BoundValue(source, property, SingleValue(initialSpeedMs)));
    }
    return element;
  }

  DataCellSpec makeTestSpec({String? name}) =>
      DataCellSpec(source.name, property.name, 'current', formatName, name: name);

  Future<void> pumpCell(
    WidgetTester tester,
    CurrentValueCell cell, {
    TestNavObserver? observer,
    CellAppearance? appearance,
    double height = 150,
  }) async {
    SharedPreferences.setMockInitialValues({});
    final settings = UiSettings(await SharedPreferences.getInstance());
    final content = SizedBox(
      width: 200,
      height: height,
      child: Row(children: [cell]),
    );
    await tester.pumpWidget(
      ChangeNotifierProvider<UiSettings>.value(
        value: settings,
        child: MaterialApp(
          navigatorObservers: [?observer],
          home: Scaffold(
            body: appearance == null
                ? content
                : Provider<CellAppearance>.value(value: appearance, child: content),
          ),
        ),
      ),
    );
  }

  group('CurrentValueCell', () {
    testWidgets('compact presentation enlarges headings while retaining values and units', (
      tester,
    ) async {
      final element = makeTestElement(initialSpeedMs: 3);
      CurrentValueCell cell() =>
          CurrentValueCell(element: element, formatter: formatter, spec: makeTestSpec());
      double displayedHeadingHeight() {
        final box = tester.renderObject<RenderBox>(find.text('AWS'));
        return box.localToGlobal(Offset(0, box.size.height)).dy - box.localToGlobal(Offset.zero).dy;
      }

      await pumpCell(tester, cell(), height: 100);
      final normalHeight = displayedHeadingHeight();
      final normalWeight = tester.widget<Text>(find.text('AWS')).style!.fontWeight;
      await pumpCell(tester, cell(), height: 100, appearance: CellAppearance.compact);
      expect(displayedHeadingHeight(), greaterThan(normalHeight * 1.4));
      expect(tester.widget<Text>(find.text('AWS')).style!.fontWeight, FontWeight.w600);
      expect(find.text('5.8'), findsOneWidget);
      expect(find.text('kt'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await pumpCell(tester, cell(), height: 100);
      expect(displayedHeadingHeight(), closeTo(normalHeight, 0.01));
      expect(tester.widget<Text>(find.text('AWS')).style!.fontWeight, normalWeight);
      await tester.pumpWidget(const SizedBox());
      element.dispose();
    });

    testWidgets('long waypoint names scale to fit the box and clear when missing', (tester) async {
      const longName = 'A very long waypoint name at the entrance to Wingfield';
      final element = ConsistentDataElement<SingleValue<String>>(
        Source.network,
        Property.waypointName,
        null,
      );
      element.updateValue(
        BoundValue<SingleValue<String>>(
          Source.network,
          Property.waypointName,
          const SingleValue(longName),
        ),
      );
      await pumpCell(
        tester,
        CurrentValueCell(
          element: element,
          formatter: formattersFor(Dimension.text)['text']!,
          spec: DataCellSpec('network', 'waypointName', 'current', 'text'),
        ),
      );
      expect(find.text(longName), findsOneWidget);
      final text = tester.renderObject<RenderBox>(find.text(longName));
      final bottomRight = text.localToGlobal(Offset(text.size.width, text.size.height));
      final topLeft = text.localToGlobal(Offset.zero);
      expect(topLeft.dx, greaterThanOrEqualTo(0));
      expect(bottomRight.dx, lessThanOrEqualTo(200));
      expect(bottomRight.dy, lessThanOrEqualTo(150));
      expect(tester.takeException(), isNull);
      element.invalidateValue();
      await tester.pump();
      expect(find.text(longName), findsNothing);
      expect(find.text('--'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      element.dispose();
    });

    testWidgets('bearing boxes show degrees on the number and reference only in the units', (
      tester,
    ) async {
      for (final property in [
        Property.courseOverGround,
        Property.heading,
        Property.waypointBearing,
      ]) {
        for (final format in ['true', 'mag']) {
          final variation = ConsistentDataElement<SingleValue<double>>(
            Source.network,
            Property.variation,
            null,
          );
          variation.updateValue(BoundValue(Source.network, Property.variation, SingleValue(-10.0)));
          final element = BearingDataElement(Source.network, variation, property, null);
          element.updateValue(BoundValue(Source.network, property, SingleValue(123.4)));
          await pumpCell(
            tester,
            CurrentValueCell(
              element: element,
              formatter: formattersFor(Dimension.bearing)[format]!,
              spec: DataCellSpec('network', property.name, 'current', format),
            ),
          );
          expect(find.text(format == 'true' ? '123°' : '133°'), findsOneWidget);
          expect(find.text(format == 'true' ? '°T' : '°M'), findsOneWidget);
          expect(find.text('123T'), findsNothing);
          expect(find.text('133M'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          element.dispose();
          variation.dispose();
        }
      }
    });

    testWidgets('marks calculated true wind with an icon and removes it for received data', (
      tester,
    ) async {
      final inputs = <String, DataElement>{
        for (final p in [
          Property.apparentWindSpeed,
          Property.apparentWindAngle,
          Property.speedThroughWater,
        ])
          p.name: ConsistentDataElement<SingleValue<double>>(source, p, null),
      };
      final element = TrueWindNumericDataElement(source, Property.trueWindSpeed, null);
      element.bindFallbackInputs(inputs);
      for (final (p, v) in [
        (Property.apparentWindSpeed, 10.0),
        (Property.apparentWindAngle, 0.0),
        (Property.speedThroughWater, 5.0),
      ]) {
        inputs[p.name]!.updateValue(BoundValue<SingleValue<double>>(source, p, SingleValue(v)));
      }
      await pumpCell(
        tester,
        CurrentValueCell(
          element: element,
          formatter: formatter,
          spec: DataCellSpec(source.name, Property.trueWindSpeed.name, 'current', 'knots'),
        ),
      );
      expect(find.byIcon(Icons.calculate_outlined), findsOneWidget);
      expect(find.text('9.7'), findsOneWidget);
      final icon = tester.getRect(find.byIcon(Icons.calculate_outlined));
      final units = tester.getRect(find.text(formatter.units!));
      expect(icon.center.dy, closeTo(units.center.dy, 1));
      expect(icon.left, greaterThanOrEqualTo(units.right));
      expect(icon.bottom, lessThan(tester.getRect(find.text('9.7')).top));
      element.updateValue(BoundValue(source, Property.trueWindSpeed, SingleValue(7.0)));
      await tester.pump();
      expect(find.byIcon(Icons.calculate_outlined), findsNothing);
      expect(find.text('13.6'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      element.dispose();
    });

    testWidgets('uses defaults when not overridden in spec', (tester) async {
      await pumpCell(
        tester,
        CurrentValueCell(element: makeTestElement(), formatter: formatter, spec: makeTestSpec()),
      );
      expect(find.text(property.shortName), findsOneWidget);
      expect(find.text(formatter.units!), findsOneWidget);
      expect(find.text(formatter.invalid), findsOneWidget);
    });

    testWidgets('uses spec name as heading when spec overrides it', (tester) async {
      await pumpCell(
        tester,
        CurrentValueCell(
          element: makeTestElement(),
          formatter: formatter,
          spec: makeTestSpec(name: 'MyAWS'),
        ),
      );
      expect(find.text('MyAWS'), findsOneWidget);
      expect(find.text(property.shortName), findsNothing);
    });

    testWidgets('displays formatted value when element has data', (tester) async {
      await pumpCell(
        tester,
        CurrentValueCell(
          element: makeTestElement(initialSpeedMs: 10.0 / metersPerSecondToKnots),
          formatter: formatter,
          spec: makeTestSpec(),
        ),
      );
      expect(find.text('10.0'), findsOneWidget);
    });

    testWidgets('updates display when element receives a new value', (tester) async {
      final element = makeTestElement();
      await pumpCell(
        tester,
        CurrentValueCell(element: element, formatter: formatter, spec: makeTestSpec()),
      );
      expect(find.text(formatter.invalid), findsOneWidget);

      element.updateValue(BoundValue(source, property, SingleValue(10.0 / metersPerSecondToKnots)));
      await tester.pump();
      expect(find.text('10.0'), findsOneWidget);
    });

    testWidgets('reverts to invalid placeholder when element is invalidated', (tester) async {
      final element = makeTestElement(initialSpeedMs: 10.0 / metersPerSecondToKnots);
      await pumpCell(
        tester,
        CurrentValueCell(element: element, formatter: formatter, spec: makeTestSpec()),
      );
      expect(find.text('10.0'), findsOneWidget);

      element.invalidateValue();
      await tester.pump();
      expect(find.text(formatter.invalid), findsOneWidget);
    });

    testWidgets('long press triggers navigation', (tester) async {
      final observer = TestNavObserver();
      await pumpCell(
        tester,
        CurrentValueCell(element: makeTestElement(), formatter: formatter, spec: makeTestSpec()),
        observer: observer,
      );
      // observer.pushCount is 1 here from the initial home route push.

      // EditCellPage needs DataSet and PageSettings providers which are impractical
      // to construct in a unit test (they start stream timers). Suppress the resulting
      // ProviderNotFoundException so we can still verify navigation was triggered.
      FlutterError.onError = (_) {};
      await tester.longPress(find.byType(GestureDetector).first);
      FlutterError.onError = FlutterError.presentError;

      expect(observer.pushCount, 2);
    });
  });
}
