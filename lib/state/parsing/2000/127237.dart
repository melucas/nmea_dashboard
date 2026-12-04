// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

part of 'common.dart';

/// Received standard heading/track status only; never constructs a control message.
/// Field positions: CANboat PGN 127237 (21-byte fast packet).
class Parser127237 extends PacketParser {
  @override
  final pgn = 127237;
  @override
  bool get fastFrame => true;

  @override
  List<BoundValue> parse(ByteData payload) {
    _validatePayloadLength(payload, 21);
    final mode = payload.getUint8(1) & 7;
    final reference = (payload.getUint8(1) >> 6) & 3;
    final rawHeading = _readUint16(payload, 5);
    final heading = rawHeading == null ? null : rawHeading * 0.0001 * radiansToDegrees;
    final validHeading = heading != null && heading <= 360 && reference <= 1;
    final description = switch (mode) {
      0 => 'Main steering',
      1 => 'Non-follow-up',
      2 => 'Follow-up',
      3 => 'Heading control standalone',
      4 => 'Heading control',
      5 => 'Track control',
      _ => '',
    };
    return [
      BoundValue<SingleValue<String>>(
        Source.network,
        Property.pilotSteeringMode,
        SingleValue(description),
      ),
      if (validHeading) boundSingleValue(heading % 360, Property.pilotHeadingToSteer),
      BoundValue<SingleValue<String>>(
        Source.network,
        Property.pilotHeadingReference,
        SingleValue(validHeading ? (reference == 0 ? 'T' : 'M') : ''),
      ),
      BoundValue<SingleValue<String>>(
        Source.network,
        Property.pilotOverride,
        SingleValue(_yesNoFlag((payload.getUint8(0) >> 6) & 3)),
      ),
    ];
  }
}
