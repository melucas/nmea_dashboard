import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:nmea_dashboard/ui/system_bars.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('independent saved bars apply at startup, changes and resume', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(DeviceServices.channel, (
      call,
    ) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        DeviceServices.channel,
        null,
      ),
    );
    SharedPreferences.setMockInitialValues({'ui_show_status_bar': false});
    final prefs = await SharedPreferences.getInstance();
    final settings = UiSettings(prefs);
    await tester.pumpWidget(SystemBars(settings: settings, child: const SizedBox()));
    expect(calls.last.arguments, {'status': false, 'navigation': true});
    for (final status in [true, false]) {
      for (final navigation in [true, false]) {
        settings.setSystemBars(status: status, navigation: navigation);
        await tester.pump();
        expect(calls.last.arguments, {'status': status, 'navigation': navigation});
        final restored = UiSettings(prefs);
        expect(restored.showStatusBar, status);
        expect(restored.showNavigationBar, navigation);
      }
    }
    final count = calls.length;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(calls.length, greaterThan(count));
    await tester.pumpWidget(const SizedBox());
  });
}
