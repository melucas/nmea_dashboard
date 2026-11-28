// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/ui/instruments/speed_depth.dart';

void main() {
  Future<void> pumpInstrument(WidgetTester tester, StackedSpeedDepthInstrument instrument) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: instrument)));
  }

  testWidgets('shows STW in knots and unmodified depth below transducer in metres', (tester) async {
    await pumpInstrument(tester, StackedSpeedDepthInstrument(speed: 3, depth: 12.4));
    expect(find.text('5.8'), findsOneWidget);
    expect(find.text('12.4'), findsOneWidget);
    expect(find.text('kt · through water'), findsOneWidget);
    expect(find.text('m · below transducer'), findsOneWidget);
    final speed = tester.getRect(find.byKey(const ValueKey('speedReadout')));
    final depth = tester.getRect(find.byKey(const ValueKey('depthReadout')));
    expect(speed.top, lessThan(depth.top));
    expect(speed.height, greaterThan(depth.height * 2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('flips order and dominance while retaining field-specific units', (tester) async {
    await pumpInstrument(
      tester,
      StackedSpeedDepthInstrument(
        speed: 3,
        depth: 10,
        depthOnTop: true,
        depthWithOffset: true,
        speedFormatter: formattersFor(Dimension.speed)['metersPerSec'],
        depthFormatter: formattersFor(Dimension.depth)['feet'],
      ),
    );
    expect(find.text('3.0'), findsOneWidget);
    expect(find.text('32.8'), findsOneWidget);
    expect(find.text('m/s · through water'), findsOneWidget);
    expect(find.text('ft · network offset'), findsOneWidget);
    final speed = tester.getRect(find.byKey(const ValueKey('speedReadout')));
    final depth = tester.getRect(find.byKey(const ValueKey('depthReadout')));
    expect(depth.top, lessThan(speed.top));
    expect(depth.height, greaterThan(speed.height * 2));
  });

  testWidgets('shows zero as valid and unavailable fields as dashes', (tester) async {
    await pumpInstrument(tester, StackedSpeedDepthInstrument(speed: 0));
    expect(find.text('0.0'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);
    await pumpInstrument(
      tester,
      StackedSpeedDepthInstrument(speed: double.nan, depth: double.infinity),
    );
    expect(find.text('--'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits small landscape panels and portrait without scrolling or overflow', (
    tester,
  ) async {
    for (final size in [const Size(480, 500), const Size(300, 180), const Size(220, 200)]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: StackedSpeedDepthInstrument(speed: 5, depth: 123.4),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(Scrollable), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
