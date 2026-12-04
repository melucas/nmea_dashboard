// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/ui/instrument_page_view.dart';

void main() {
  late PageController controller;
  Future<void> mount(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    controller = PageController(initialPage: 1);
    await tester.pumpWidget(
      MaterialApp(
        home: InstrumentPageView(
          controller: controller,
          children: [for (var i = 0; i < 3; i++) Center(child: Text('Page $i'))],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> slowDrag(WidgetTester tester, double distance) async {
    final gesture = await tester.startGesture(const Offset(500, 300));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(distance / 10, 0));
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Release without flick velocity so the distance threshold decides.
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  }

  testWidgets('slow drags over one quarter advance in both directions', (tester) async {
    await mount(tester);
    await slowDrag(tester, -320);
    expect(controller.page, 2);
    await slowDrag(tester, 320);
    expect(controller.page, 1);
    await slowDrag(tester, 320);
    expect(controller.page, 0);
    await finish(tester);
  });

  testWidgets('small slow drags snap back in both directions', (tester) async {
    await mount(tester);
    await slowDrag(tester, -180);
    expect(controller.page, 1);
    await slowDrag(tester, 180);
    expect(controller.page, 1);
    await finish(tester);
  });

  testWidgets('short quick flicks still advance and edges stay bounded', (tester) async {
    await mount(tester);
    await tester.fling(find.byType(PageView), const Offset(-120, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 2);
    await slowDrag(tester, -320);
    expect(controller.page, 2);
    await tester.fling(find.byType(PageView), const Offset(120, 0), 1000);
    await tester.pumpAndSettle();
    expect(controller.page, 1);
    controller.jumpToPage(0);
    await tester.pumpAndSettle();
    await slowDrag(tester, 320);
    expect(controller.page, 0);
    await finish(tester);
  });

  testWidgets('programmatic page changes remain usable before the next drag', (tester) async {
    await mount(tester);
    controller.animateToPage(2, duration: const Duration(milliseconds: 250), curve: Curves.ease);
    await tester.pumpAndSettle();
    expect(controller.page, 2);
    await slowDrag(tester, 320);
    expect(controller.page, 1);
    await finish(tester);
  });
}
