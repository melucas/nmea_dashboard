// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

part of 'common.dart';

class WplParser extends SentenceParser {
  @override
  final type = 'WPL';

  (String, DoubleValue<double>) decode(List<String> fields) {
    _validateFieldCount(fields, 5);
    if (!RegExp(r'^\d{4}\.\d+$').hasMatch(fields[0]) ||
        !RegExp(r'^\d{5}\.\d+$').hasMatch(fields[2])) {
      throw const FormatException('Invalid waypoint coordinates');
    }
    final latitude = _parseLatitude(fields[0], fields[1]);
    final longitude = _parseLongitude(fields[2], fields[3]);
    final name = fields[4].trim();
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        double.parse(fields[0].substring(2)) >= 60 ||
        double.parse(fields[2].substring(3)) >= 60 ||
        name.isEmpty) {
      throw const FormatException('Invalid waypoint position');
    }
    return (name, DoubleValue(latitude, longitude));
  }

  @override
  List<BoundValue> parse(List<String> fields) {
    decode(fields);
    return [];
  }
}
