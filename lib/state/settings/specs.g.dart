// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'specs.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DerivedDataSpec _$DerivedDataSpecFromJson(Map<String, dynamic> json) => DerivedDataSpec(
  json['name'] as String,
  json['inputSource'] as String,
  json['inputElement'] as String,
  json['inputFormat'] as String,
  json['operation'] as String,
  (json['operand'] as num).toDouble(),
);

Map<String, dynamic> _$DerivedDataSpecToJson(DerivedDataSpec instance) => <String, dynamic>{
  'name': instance.name,
  'inputSource': instance.inputSource,
  'inputElement': instance.inputElement,
  'inputFormat': instance.inputFormat,
  'operation': instance.operation,
  'operand': instance.operand,
};

MultiWindSpec _$MultiWindSpecFromJson(Map<String, dynamic> json) => MultiWindSpec(
  depthOnTop: json['depthOnTop'] as bool? ?? false,
  speedFormat: json['speedFormat'] as String? ?? 'knots',
  depthFormat: json['depthFormat'] as String? ?? 'meters',
  depthWithOffset: json['depthWithOffset'] as bool? ?? false,
);

Map<String, dynamic> _$MultiWindSpecToJson(MultiWindSpec instance) => <String, dynamic>{
  'depthOnTop': instance.depthOnTop,
  'speedFormat': instance.speedFormat,
  'depthFormat': instance.depthFormat,
  'depthWithOffset': instance.depthWithOffset,
};

NavigationSpec _$NavigationSpecFromJson(Map<String, dynamic> json) =>
    NavigationSpec(showCog: json['showCog'] as bool? ?? true);

Map<String, dynamic> _$NavigationSpecToJson(NavigationSpec instance) => <String, dynamic>{
  'showCog': instance.showCog,
};

DataPageSpec _$DataPageSpecFromJson(Map<String, dynamic> json) => DataPageSpec(
  json['name'] as String,
  (json['cells'] as List<dynamic>)
      .map((e) => DataCellSpec.fromJson(e as Map<String, dynamic>))
      .toList(),
  layout: json['layout'] as String? ?? 'grid',
  visible: json['visible'] as bool? ?? true,
  startup: json['startup'] as bool? ?? false,
  multiWind: json['multiWind'] == null
      ? null
      : MultiWindSpec.fromJson(json['multiWind'] as Map<String, dynamic>),
  windCenter: json['windCenter'] as String?,
  windDampingSeconds: (json['windDampingSeconds'] as num?)?.toInt(),
  showWaypointName: json['showWaypointName'] as bool?,
  windLeftRows: (json['windLeftRows'] as num?)?.toInt(),
  windBar: json['windBar'] as String?,
  crossTrackScaleMeters: (json['crossTrackScaleMeters'] as num?)?.toDouble(),
  multiCells: (json['multiCells'] as List<dynamic>?)
      ?.map((e) => DataCellSpec.fromJson(e as Map<String, dynamic>))
      .toList(),
  navigation: json['navigation'] == null
      ? null
      : NavigationSpec.fromJson(json['navigation'] as Map<String, dynamic>),
  windCells: (json['windCells'] as List<dynamic>?)
      ?.map((e) => DataCellSpec.fromJson(e as Map<String, dynamic>))
      .toList(),
);

Map<String, dynamic> _$DataPageSpecToJson(DataPageSpec instance) => <String, dynamic>{
  'name': instance.name,
  'visible': ?_visibleToJson(instance.visible),
  'startup': ?_startupToJson(instance.startup),
  'layout': instance.layout,
  'multiWind': ?instance.multiWind?.toJson(),
  'windCenter': ?instance.windCenter,
  'windDampingSeconds': ?instance.windDampingSeconds,
  'showWaypointName': ?instance.showWaypointName,
  'windBar': ?instance.windBar,
  'crossTrackScaleMeters': ?instance.crossTrackScaleMeters,
  'navigation': ?instance.navigation?.toJson(),
  'windLeftRows': ?instance.windLeftRows,
  'windCells': ?instance.windCells?.map((e) => e.toJson()).toList(),
  'multiCells': ?instance.multiCells?.map((e) => e.toJson()).toList(),
  'cells': instance.cells.map((e) => e.toJson()).toList(),
};

DataCellSpec _$DataCellSpecFromJson(Map<String, dynamic> json) => DataCellSpec(
  json['source'] as String,
  json['element'] as String,
  json['type'] as String? ?? 'current',
  json['format'] as String,
  name: json['name'] as String?,
  statsInterval: json['statsInterval'] as String?,
  historyInterval: json['historyInterval'] as String?,
);

Map<String, dynamic> _$DataCellSpecToJson(DataCellSpec instance) => <String, dynamic>{
  'source': instance.source,
  'element': instance.element,
  'type': instance.type,
  'statsInterval': ?instance.statsInterval,
  'historyInterval': ?instance.historyInterval,
  'format': instance.format,
  'name': ?instance.name,
};

AlarmSpec _$AlarmSpecFromJson(Map<String, dynamic> json) => AlarmSpec(
  json['source'] as String,
  json['element'] as String,
  json['type'] as String,
  json['format'] as String,
  averagingInterval: json['averagingInterval'] as String?,
  min: (json['min'] as num?)?.toDouble(),
  max: (json['max'] as num?)?.toDouble(),
  sound: json['sound'] as String?,
);

Map<String, dynamic> _$AlarmSpecToJson(AlarmSpec instance) => <String, dynamic>{
  'source': instance.source,
  'element': instance.element,
  'type': instance.type,
  'averagingInterval': ?instance.averagingInterval,
  'format': instance.format,
  'min': ?instance.min,
  'max': ?instance.max,
  'sound': ?instance.sound,
};
