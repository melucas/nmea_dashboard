// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/network.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/state/values.dart';

import '../test/state/network_utils.dart';

// Explicit, live diagnostic; kept outside test/ so normal tests stay independent
// of external traffic. Run: flutter test tool/check_udp_test.dart --reporter expanded
const _port = int.fromEnvironment('UDP_PORT', defaultValue: 2001);
const _seconds = int.fromEnvironment('UDP_SECONDS', defaultValue: 20);

String _display(BoundValue value) {
  // Network bearings have not yet passed through BearingDataElement, which
  // adds variation metadata required by the dashboard's bearing formatters.
  final rawValue = value.value;
  if (value.property.dimension == Dimension.bearing && rawValue is SingleValue<double>) {
    return '${rawValue.data.toStringAsFixed(1)}° (decoded bearing)';
  }
  final formats = formattersFor(value.property.dimension).values;
  final formatter = formats.firstWhere((f) => f.isDefault, orElse: () => formats.first);
  return '${formatter.format(value.value)} ${formatter.units ?? ''}'.trim();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('receive live Yacht Devices RAW UDP', () async {
    expect(_port, inInclusiveRange(1, 65535));
    expect(_seconds, inInclusiveRange(1, 300));
    // The app deliberately retries socket failures. Check here first so this
    // diagnostic reports a local port conflict immediately rather than retrying.
    try {
      final probe = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _port,
        reuseAddress: false,
      );
      probe.close();
    } on SocketException catch (error) {
      fail(
        'Cannot open local UDP $_port: $error. If the transmitter runs on this '
        'computer, use an automatic source port and destination $_port, or choose '
        'another destination with --dart-define=UDP_PORT=<port>.',
      );
    }
    final settings = (await emptySettings())
      ..set(mode: NetworkMode.udpListen, port: _port, protocol: NetworkProtocol.nmea2000raw);
    final latest = <Property, BoundValue>{};
    final counts = <Property, int>{};
    final lastPrinted = <Property, DateTime>{};
    final errors = <Object>[];
    final logSubscription = Logger.root.onRecord.listen((record) {
      if (record.level >= Level.WARNING) {
        stdout.writeln('${record.level.name}: ${record.message}');
      }
    });
    final subscription = valuesFromNetwork(settings, customReconnectTrigger: FakeReconnectTrigger())
        .listen((value) {
          if (value == null) {
            return;
          }
          final property = value.property;
          latest[property] = value;
          counts.update(property, (count) => count + 1, ifAbsent: () => 1);
          final now = DateTime.now();
          if (!lastPrinted.containsKey(property) ||
              now.difference(lastPrinted[property]!) >= const Duration(seconds: 2)) {
            stdout.writeln('${property.name}: ${_display(value)}');
            lastPrinted[property] = now;
          }
        }, onError: errors.add);

    stdout.writeln('Listening on all IPv4 interfaces, UDP $_port, YD RAW, for $_seconds seconds.');
    try {
      await Future<void>.delayed(const Duration(seconds: _seconds));
    } finally {
      await subscription.cancel();
      await logSubscription.cancel();
    }
    stdout.writeln('\nDecoded properties (last samples, not persistent live/stale state):');
    final properties = latest.keys.toList()..sort((a, b) => a.name.compareTo(b.name));
    for (final property in properties) {
      stdout.writeln(
        '${property.name}: ${_display(latest[property]!)} (${counts[property]} updates)',
      );
    }
    for (final property in [
      Property.apparentWindSpeed,
      Property.apparentWindAngle,
      Property.trueWindSpeed,
      Property.trueWindAngle,
    ]) {
      if (!latest.containsKey(property)) {
        stdout.writeln('${property.name}: no decoded data during capture');
      }
    }
    expect(errors, isEmpty, reason: 'The receive stream reported errors.');
    expect(
      latest,
      isNotEmpty,
      reason:
          'No supported values decoded. Check transmitter, UDP port, broadcast delivery, '
          'Windows Firewall, and RAW line format. This does not by itself prove that no packets arrived.',
    );
  }, timeout: const Timeout(Duration(seconds: _seconds + 30)));
}
