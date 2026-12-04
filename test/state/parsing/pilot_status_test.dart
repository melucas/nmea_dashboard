import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/parsing/2000/common.dart';
import 'package:nmea_dashboard/state/parsing/0183/common.dart';
import 'package:nmea_dashboard/state/parsing/validators.dart';
import 'package:nmea_dashboard/state/values.dart';

void main() {
  List<BoundValue> parse(int pgn, List<int> bytes) => Nmea2000Parser().parse(
    ValidatedMessage(pgn, 0x23, ByteData.sublistView(Uint8List.fromList(bytes))),
  );
  String text(List<BoundValue> values, Property property) =>
      (values.singleWhere((v) => v.property == property).value as SingleValue<String>).data;

  test('127237 decodes actual steering enums and original target reference', () {
    // Override yes; track control; magnetic reference; heading 180 deg (31416 * .0001 rad).
    final bytes = List.filled(21, 0xff)
      ..[0] = 0x40
      ..[1] = 0x45
      ..[5] = 0xb8
      ..[6] = 0x7a;
    final values = parse(127237, bytes);
    expect(text(values, Property.pilotSteeringMode), 'Track control');
    expect(text(values, Property.pilotHeadingReference), 'M');
    expect(text(values, Property.pilotOverride), 'Yes');
    final heading =
        values.singleWhere((v) => v.property == Property.pilotHeadingToSteer).value
            as SingleValue<double>;
    expect(heading.data, closeTo(180, 0.001));
    expect(values.any((v) => v.property == Property.heading), isFalse);
    bytes[1] = 4;
    expect(text(parse(127237, bytes), Property.pilotSteeringMode), 'Heading control');
    expect(text(parse(127237, bytes), Property.pilotHeadingReference), 'T');
    bytes[1] = 0;
    expect(text(parse(127237, bytes), Property.pilotSteeringMode), 'Main steering');
  });

  test('127237 unavailable/reserved fields never invent a mode or heading reference', () {
    for (final flags in [0xff, 0x86, 0xc7]) {
      final bytes = List.filled(21, 0xff)..[1] = flags;
      final values = parse(127237, bytes);
      expect(text(values, Property.pilotSteeringMode), '');
      expect(text(values, Property.pilotHeadingReference), '');
      expect(text(values, Property.pilotOverride), '');
      expect(values.any((v) => v.property == Property.pilotHeadingToSteer), isFalse);
    }
    final bytes = List.filled(21, 0xff)..[1] = 4;
    expect(text(parse(127237, bytes), Property.pilotHeadingReference), '');
    expect(() => parse(127237, bytes.sublist(1)), throwsFormatException);
  });

  test('129284 keeps arrival, passed waypoint and target identity separate', () {
    final bytes = List.filled(34, 0xff)
      ..[5] = 0x14
      ..[20] = 0x2a
      ..[21] = 0
      ..[22] = 0
      ..[23] = 0;
    final values = parse(129284, bytes);
    expect(text(values, Property.waypointArrival), 'Yes');
    expect(text(values, Property.waypointPassed), 'Yes');
    expect(text(values, Property.waypointId), '42');
    bytes[5] = 0x20;
    final changed = parse(129284, bytes);
    expect(text(changed, Property.waypointArrival), '');
    expect(text(changed, Property.waypointPassed), 'No');
    bytes[5] = 0x0c;
    expect(text(parse(129284, bytes), Property.waypointPassed), '');
  });

  test('129283 termination is decoded even without an XTE measurement', () {
    final bytes = [0xff, 0x40, 0xff, 0xff, 0xff, 0x7f, 0xff, 0xff];
    expect(text(parse(129283, bytes), Property.navigationTerminated), 'Yes');
    bytes[1] = 0x80;
    expect(text(parse(129283, bytes), Property.navigationTerminated), '');
    bytes[1] = 0;
    expect(text(parse(129283, bytes), Property.navigationTerminated), 'No');
  });

  test('RMB arrival is cleared on invalid navigation; unknown stays unknown', () {
    String arrival(String status, String arrived) {
      final fields = '$status,0.1,R,FROM,TO,4514.0,N,08117.0,W,1.0,90,5,$arrived,A'.split(',');
      final values = RmbParser().parse(fields);
      return text(values, Property.waypointArrival);
    }

    expect(arrival('A', 'A'), 'Yes');
    expect(arrival('A', 'V'), 'No');
    expect(arrival('A', ''), '');
    expect(arrival('V', 'A'), '');
  });
}
