// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

part of 'common.dart';

class Parser129284 extends PacketParser {
  @override
  final pgn = 129284;

  @override
  bool get fastFrame => true;

  @override
  List<BoundValue> parse(ByteData payload) {
    _validatePayloadLength(payload, 34);
    final reference = payload.getUint8(5) & 0x03;
    final wptRange = _scaleIfNotNull(_readUint32(payload, 1), 0.01);
    final wptBearing = _scaleIfNotNull(_readUint16(payload, 14), 0.0001 * radiansToDegrees);

    final flags = payload.getUint8(5);
    BoundValue<SingleValue<String>> text(Property property, String value) =>
        BoundValue(Source.network, property, SingleValue(value));
    final destination = _readUint32(payload, 20);
    final values = <BoundValue>[
      text(Property.waypointArrival, _yesNoFlag((flags >> 4) & 3)),
      text(Property.waypointPassed, _yesNoFlag((flags >> 2) & 3)),
      text(
        Property.waypointId,
        destination == null || destination > 0xfffffffc ? '' : destination.toString(),
      ),
    ];
    if (wptRange != null) {
      values.add(boundSingleValue(wptRange, Property.waypointRange));
    }
    // Only process bearing when reported as true.
    if (wptBearing != null && reference == 0) {
      values.add(boundSingleValue(wptBearing, Property.waypointBearing));
    }
    values.add(
      boundSingleValue(
        wptRange != null && wptBearing != null && reference == 0 ? 1 : 0,
        Property.activeWaypoint,
      ),
    );
    return values;
  }
}
