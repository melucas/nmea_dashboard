// Copyright Jody M Sankey 2023
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:logging/logging.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';

// Use `dart run build_runner build` to update the generated specs.g.dart.

/// This allows the other class to access private members in
/// the JsonSerializable generated file.
part 'specs.g.dart';

final _log = Logger('Specs');

/// A unique identifier for specifications.
class SpecKey extends ValueKey<int> {
  const SpecKey(super.value);

  static int _nextValue = 1;

  static SpecKey make() {
    _nextValue += 1;
    return SpecKey(_nextValue - 1);
  }
}

/// A serializable specification that may be used to recreate an
/// element of derived data.
@JsonSerializable()
class DerivedDataSpec {
  /// A unique identifier within the current power cycle.
  @JsonKey(includeToJson: false, includeFromJson: false)
  final SpecKey key;

  /// The name of the derived data field.
  final String name;

  /// The name of the input source.
  final String inputSource;

  /// The name of the input element within source.
  final String inputElement;

  /// The units in which to work with the input.
  final String inputFormat;

  /// The operation to apply to the input data element.
  final String operation;

  /// The value to feed into the operation.
  final double operand;

  DerivedDataSpec(
    this.name,
    this.inputSource,
    this.inputElement,
    this.inputFormat,
    this.operation,
    this.operand, {
    SpecKey? key,
  }) : key = key ?? SpecKey.make();

  factory DerivedDataSpec.fromJson(Map<String, dynamic> json) => _$DerivedDataSpecFromJson(json);

  Map<String, dynamic> toJson() => _$DerivedDataSpecToJson(this);
}

/// Options for the stacked speed/depth and wind page. Kept separate from grid
/// cells so changing layout never replaces a user's configured cells.
@JsonSerializable()
class MultiWindSpec {
  @JsonKey(defaultValue: false)
  final bool depthOnTop;

  @JsonKey(defaultValue: 'knots')
  final String speedFormat;

  @JsonKey(defaultValue: 'meters')
  final String depthFormat;

  /// Use the already offset network property, applying no additional offset.
  @JsonKey(defaultValue: false)
  final bool depthWithOffset;

  const MultiWindSpec({
    this.depthOnTop = false,
    this.speedFormat = 'knots',
    this.depthFormat = 'meters',
    this.depthWithOffset = false,
  });

  factory MultiWindSpec.fromJson(Map<String, dynamic> json) => _$MultiWindSpecFromJson(json);

  Map<String, dynamic> toJson() => _$MultiWindSpecToJson(this);
}

/// Navigation-only overlays on the bow-relative wind dial.
@JsonSerializable()
class NavigationSpec {
  @JsonKey(defaultValue: true)
  final bool showCog;

  const NavigationSpec({this.showCog = true});

  factory NavigationSpec.fromJson(Map<String, dynamic> json) => _$NavigationSpecFromJson(json);
  Map<String, dynamic> toJson() => _$NavigationSpecToJson(this);
}

// Omit new defaults so unchanged legacy page JSON stays unchanged.
bool? _visibleToJson(bool visible) => visible ? null : false;
bool? _startupToJson(bool startup) => startup ? true : null;

/// A serializable specification that may be used to recreate a table
/// of data elements.
@JsonSerializable(explicitToJson: true)
class DataPageSpec extends ChangeNotifier {
  /// A unique identifier within the current power cycle.
  @JsonKey(includeToJson: false, includeFromJson: false)
  final SpecKey key;

  /// A short name for the page
  final String name;

  /// Visibility and preferred startup belong to the page, so exports retain them.
  @JsonKey(defaultValue: true, includeIfNull: false, toJson: _visibleToJson)
  bool visible;
  @JsonKey(defaultValue: false, includeIfNull: false, toJson: _startupToJson)
  bool startup;

  /// The page layout: grid, wind, multiWind, windReadouts, or pilot.
  @JsonKey(defaultValue: 'grid')
  final String layout;

  @JsonKey(includeIfNull: false)
  final MultiWindSpec? multiWind;

  /// Centre wind reading; absent or unknown values use apparent wind speed.
  @JsonKey(includeIfNull: false)
  final String? windCenter;

  /// Wind display response time in seconds; zero disables damping.
  @JsonKey(includeIfNull: false)
  final int? windDampingSeconds;

  @JsonKey(includeIfNull: false)
  final bool? showWaypointName;

  /// Optional bottom bar: rudder or crossTrack; absent means off.
  @JsonKey(includeIfNull: false)
  final String? windBar;

  @JsonKey(includeIfNull: false)
  final double? crossTrackScaleMeters;

  @JsonKey(includeIfNull: false)
  final NavigationSpec? navigation;

  /// Additional left boxes use slots 8 and 9, preserving existing right slots.
  @JsonKey(includeIfNull: false)
  final int? windLeftRows;

  /// Four readouts per side with optional two additional left readouts.
  @JsonKey(includeIfNull: false)
  final List<DataCellSpec>? windCells;

  /// Optional editable stacked readings, first slot then second slot.
  @JsonKey(includeIfNull: false)
  List<DataCellSpec>? multiCells;

  /// A map from a CellKey to the list index for fast lookup.
  @JsonKey(includeToJson: false, includeFromJson: false)
  final Map<SpecKey, int> _cellMap;

  /// The data to display in the table
  final List<DataCellSpec> cells;

  DataPageSpec(
    this.name,
    this.cells, {
    this.layout = 'grid',
    this.visible = true,
    this.startup = false,
    this.multiWind,
    this.windCenter,
    this.windDampingSeconds,
    this.showWaypointName,
    this.windLeftRows,
    this.windBar,
    this.crossTrackScaleMeters,
    List<DataCellSpec>? multiCells,
    NavigationSpec? navigation,
    List<DataCellSpec>? windCells,
    SpecKey? key,
  }) : multiCells = multiCells == null ? null : [...multiCells],
       navigation =
           navigation ??
           (layout == 'windReadouts' &&
                   [
                     'speedOverGround,courseOverGround,heading,depthUncalibrated,waypointRange,waypointBearing,crossTrackError,gpsPosition',
                     'speedOverGround,courseOverGround,heading,depthUncalibrated,waypointRange,waypointBearing,waypointName,gpsPosition',
                   ].contains(windCells?.map((c) => c.element).join(','))
               ? const NavigationSpec()
               : null),
       windCells = layout == 'windReadouts'
           ? [
               ...?windCells,
               for (int i = windCells?.length ?? 0; i < (windLeftRows == 6 ? 10 : 8); i++)
                 DataCellSpec('unset', '', 'current', ''),
             ]
           : windCells,
       key = key ?? SpecKey.make(),
       _cellMap = {} {
    for (int i = 0; i < cells.length; i++) {
      _cellMap[cells[i].key] = i;
    }
    for (int i = this.multiCells?.length ?? 2; i < 2; i++) {
      this.multiCells!.add(defaultMultiCells[i]);
    }
  }

  /// Returns true iff the page contains the supplied cellKey.
  bool containsCell(SpecKey cellKey) {
    return _cellMap[cellKey] != null ||
        (windCells?.any((c) => c.key == cellKey) ?? false) ||
        (multiCells?.any((c) => c.key == cellKey) ?? false);
  }

  /// Legacy defaults become ordinary cell definitions on the first saved edit.
  List<DataCellSpec> get defaultMultiCells {
    final options = multiWind ?? const MultiWindSpec();
    return [
      DataCellSpec(
        'network',
        'speedThroughWater',
        'current',
        formattersFor(Dimension.speed).containsKey(options.speedFormat)
            ? options.speedFormat
            : 'knots',
      ),
      DataCellSpec(
        'network',
        options.depthWithOffset ? 'depthWithOffset' : 'depthUncalibrated',
        'current',
        formattersFor(Dimension.depth).containsKey(options.depthFormat)
            ? options.depthFormat
            : 'meters',
      ),
    ];
  }

  /// Exchanges complete reading definitions; visual top remains the larger slot.
  void swapMultiCells() {
    if (layout != 'multiWind') {
      return;
    }
    final readings = multiCells ?? defaultMultiCells;
    multiCells = [readings[1], readings[0], ...readings.skip(2)];
    notifyListeners();
  }

  void updateMultiCell(int index, DataCellSpec cellSpec) {
    multiCells ??= defaultMultiCells;
    multiCells![index] = cellSpec;
    notifyListeners();
  }

  /// Updates the supplied specification, assuming its key was already present.
  void updateCell(DataCellSpec cellSpec) {
    final multiIndex = multiCells?.indexWhere((c) => c.key == cellSpec.key) ?? -1;
    if (multiIndex >= 0) {
      updateMultiCell(multiIndex, cellSpec);
      return;
    }
    final windIndex = windCells?.indexWhere((c) => c.key == cellSpec.key) ?? -1;
    if (windIndex >= 0) {
      windCells![windIndex] = cellSpec;
      notifyListeners();
      return;
    }
    final idx = _cellMap[cellSpec.key];
    if (idx == null) {
      _log.warning('Could not find cell to update ${cellSpec.key}');
    } else {
      cells[idx] = cellSpec;
      notifyListeners();
    }
  }

  factory DataPageSpec.fromJson(Map<String, dynamic> json) => _$DataPageSpecFromJson(json);

  Map<String, dynamic> toJson() => _$DataPageSpecToJson(this);
}

/// A serializable specification that may be used to recreate a displayable
/// data element.
@JsonSerializable()
class DataCellSpec {
  /// A unique identifier within the current power cycle.
  @JsonKey(includeToJson: false, includeFromJson: false)
  final SpecKey key;

  /// The name of the source.
  final String source;

  /// The name of the element supplying data within source.
  final String element;

  /// The type of cell, e.g. current value or history.
  @JsonKey(defaultValue: 'current')
  final String type;

  /// The stats interval, only populated for average cell types.
  @JsonKey(includeIfNull: false)
  final String? statsInterval;

  /// The history interval, only populated for history cell types.
  @JsonKey(includeIfNull: false)
  final String? historyInterval;

  /// The format to use when rendering the element.
  final String format;

  /// An optional name to override the source name on display.
  @JsonKey(includeIfNull: false)
  final String? name;

  DataCellSpec(
    this.source,
    this.element,
    this.type,
    this.format, {
    this.name,
    this.statsInterval,
    this.historyInterval,
    SpecKey? key,
  }) : key = key ?? SpecKey.make();

  factory DataCellSpec.fromJson(Map<String, dynamic> json) => _$DataCellSpecFromJson(json);

  Map<String, dynamic> toJson() => _$DataCellSpecToJson(this);
}

/// A serializable specification that may be used to recreate an alarm.
@JsonSerializable()
class AlarmSpec {
  /// A unique identifier within the current power cycle.
  @JsonKey(includeToJson: false, includeFromJson: false)
  final SpecKey key;

  /// The name of the source.
  final String source;

  /// The name of the element to monitor within the source.
  final String element;

  /// The type of alert, currently caution or warning.
  final String type;

  /// The data averaging interval, if null implies no averaging.
  @JsonKey(includeIfNull: false)
  final String? averagingInterval;

  /// The format to use to interpret the min and max values.
  final String format;

  /// The minimum value below which the alarm will trigger, expressed in format units.
  /// At least one of min or max will be populated.
  @JsonKey(includeIfNull: false)
  final double? min;

  /// The maximum value above which the alarm will trigger, expressed in format units.
  /// At least one of min or max will be populated.
  @JsonKey(includeIfNull: false)
  final double? max;

  /// The sound to play for this alert (only applies to warnings).
  @JsonKey(includeIfNull: false)
  final String? sound;

  AlarmSpec(
    this.source,
    this.element,
    this.type,
    this.format, {
    this.averagingInterval,
    this.min,
    this.max,
    this.sound,
    SpecKey? key,
  }) : key = key ?? SpecKey.make();

  factory AlarmSpec.fromJson(Map<String, dynamic> json) => _$AlarmSpecFromJson(json);

  Map<String, dynamic> toJson() => _$AlarmSpecToJson(this);
}

/// Display response times, distinct from per-cell averaging windows.
enum WindDamping {
  off('Off', Duration.zero),
  light('Light (2 s)', Duration(seconds: 2)),
  medium('Medium (5 s)', Duration(seconds: 5)),
  heavy('Heavy (10 s)', Duration(seconds: 10));

  final String description;
  final Duration response;
  const WindDamping(this.description, this.response);

  static WindDamping fromSeconds(int? seconds) =>
      values.firstWhere((value) => value.response.inSeconds == seconds, orElse: () => off);
}
