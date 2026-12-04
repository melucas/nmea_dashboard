// Copyright Jody M Sankey 2026
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

part of 'common.dart';

class RmbParser extends SentenceParser {
  @override
  final type = 'RMB';

  @override
  List<BoundValue> parse(List<String> fields) {
    _validateMinFieldCount(fields, 13);
    if (fields[0] == 'V' || (fields.length > 13 && fields[13] == 'N')) {
      return [
        BoundValue<SingleValue<String>>(
          Source.network,
          Property.waypointArrival,
          const SingleValue(''),
        ),
        BoundValue<SingleValue<String>>(
          Source.network,
          Property.waypointName,
          const SingleValue(''),
        ),
        boundSingleValue(0, Property.activeWaypoint),
      ];
    }
    _validateValidityIndicator(fields, index: 0);

    final ret = <BoundValue<SingleValue<double>>?>[];
    if (fields[9].isNotEmpty) {
      final range = double.parse(fields[9]) / metersToNauticalMiles;
      ret.add(boundSingleValue(range, Property.waypointRange, tier: 2));
    }
    if (fields[10].isNotEmpty) {
      ret.add(_parseSingleValue(fields[10], Property.waypointBearing, tier: 2));
    }
    if (fields[1].isNotEmpty) {
      final xte = _parseCrossTrackError(fields[1], fields[2]);
      ret.add(boundSingleValue(xte, Property.crossTrackError, tier: 2));
    }
    return [
      BoundValue<SingleValue<String>>(
        Source.network,
        Property.waypointArrival,
        SingleValue(
          fields[12] == 'A'
              ? 'Yes'
              : fields[12] == 'V'
              ? 'No'
              : '',
        ),
      ),
      ...ret.nonNulls,
      BoundValue<SingleValue<String>>(
        Source.network,
        Property.waypointName,
        SingleValue(fields[9].isNotEmpty && fields[10].isNotEmpty ? fields[4].trim() : ''),
      ),
      boundSingleValue(
        fields[9].isNotEmpty && fields[10].isNotEmpty ? 1 : 0,
        Property.activeWaypoint,
      ),
    ];
  }
}
