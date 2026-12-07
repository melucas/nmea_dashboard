// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'dart:convert';
import 'dart:io';

import 'package:nmea_dashboard/state/alarms.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/derived_data.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';

enum ConfigurationSection {
  pages('Pages', 'Page order, labels, units and instrument options'),
  userInterface('User interface', 'Theme, fonts, preferred units, screen awake and Android bars'),
  network('Network', 'Connection, protocol, port, data expiry and default variation'),
  alarms('Alarms', 'Alarm definitions, notifications and silence duration'),
  derived('Calculated values', 'Custom derived-value definitions');

  final String title;
  final String description;
  const ConfigurationSection(this.title, this.description);
}

/// A bounded, versioned snapshot of explicit configuration, never a preferences dump.
/// Parsing validates the entire file before any existing setting can be changed.
class ConfigurationFile {
  static const maxBytes = 2 * 1024 * 1024;
  final Map<String, dynamic> _sections;
  ConfigurationFile._(this._sections);

  Set<ConfigurationSection> get sections => {
    for (final section in ConfigurationSection.values)
      if (_sections.containsKey(section.name)) section,
  };

  List<DataPageSpec> get pages =>
      _sections.containsKey('pages') ? PageSettings.parseFile(jsonEncode(_sections['pages'])) : [];

  List<DerivedDataSpec> get derived => [
    for (final entry in (_sections['derived'] as List? ?? [])) DerivedDataSpec.fromJson(entry),
  ];

  List<AlarmSpec> get alarms => [
    for (final entry in (_sections['alarms']?['definitions'] as List? ?? []))
      AlarmSpec.fromJson(entry),
  ];

  static ConfigurationFile capture(Settings settings, Set<ConfigurationSection> selected) {
    final ui = settings.ui;
    final network = settings.network;
    final file = ConfigurationFile._({
      if (selected.contains(ConfigurationSection.pages))
        'pages': settings.pages.dataPageSpecs.map((page) => page.toJson()).toList(),
      if (selected.contains(ConfigurationSection.userInterface))
        'userInterface': {
          'nightMode': ui.nightMode,
          'darkTheme': ui.darkTheme,
          'valueFont': ui.valueFont,
          'headingFont': ui.headingFont,
          'maxHeading': ui.maxHeading.name,
          'keepScreenAwake': ui.keepScreenAwake,
          'showStatusBar': ui.showStatusBar,
          'showNavigationBar': ui.showNavigationBar,
          'formatUsage': settings.formatPreferences.exportUsage(),
        },
      if (selected.contains(ConfigurationSection.network))
        'network': {
          'mode': network.mode.name,
          'address': network.ipAddress.address,
          'port': network.port,
          'protocol': network.protocol.name,
          'requireChecksum': network.requireChecksum,
          'stalenessSeconds': network.staleness.inSeconds,
          'defaultVariationEnabled': network.defaultVariationEnabled,
          'defaultVariationValue': network.defaultVariationValue,
        },
      if (selected.contains(ConfigurationSection.alarms))
        'alarms': {
          'definitions': settings.alarm.alarmSpecs.map((alarm) => alarm.toJson()).toList(),
          'notificationsEnabled': settings.alarm.notificationsEnabled,
          'silenceSeconds': ui.alarmSilenceTime?.inSeconds ?? 0,
        },
      if (selected.contains(ConfigurationSection.derived))
        'derived': settings.derived.derivedDataSpecs.map((value) => value.toJson()).toList(),
    });
    return parse(file.toText());
  }

  String toText() => const JsonEncoder.withIndent(
    '  ',
  ).convert({'format': 'nmea-dashboard-configuration', 'version': 1, 'sections': _sections});

  static ConfigurationFile parse(String text) {
    if (utf8.encode(text).length > maxBytes) {
      throw const FormatException('Configuration file exceeds 2 MB');
    }
    final decoded = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
    if (decoded is! Map<String, dynamic> || decoded['format'] != 'nmea-dashboard-configuration') {
      final legacyPages = PageSettings.parseFile(text);
      return ConfigurationFile._({'pages': legacyPages.map((page) => page.toJson()).toList()});
    }
    if (decoded['version'] is! int || decoded['version'] != 1) {
      throw const FormatException('Unsupported configuration-file version');
    }
    final sections = decoded['sections'];
    if (sections is! Map<String, dynamic> ||
        sections.isEmpty ||
        sections.keys.any((key) => !ConfigurationSection.values.any((s) => s.name == key))) {
      throw const FormatException('Invalid or unsupported configuration sections');
    }
    final file = ConfigurationFile._(sections);
    try {
      file._validate();
    } on TypeError {
      throw const FormatException('Invalid configuration field types');
    } on ArgumentError {
      throw const FormatException('Invalid configuration field value');
    }
    return file;
  }

  static void _require(bool valid, String message) {
    if (!valid) {
      throw FormatException(message);
    }
  }

  static bool _integer(Object? value, int min, int max) =>
      value is int && value >= min && value <= max;

  void _validate() {
    if (_sections.containsKey('pages')) {
      pages; // Reuse the existing layout, count and visibility validation.
    }
    if (_sections.containsKey('userInterface')) {
      final ui = _sections['userInterface'] as Map<String, dynamic>;
      for (final name in [
        'nightMode',
        'darkTheme',
        'keepScreenAwake',
        'showStatusBar',
        'showNavigationBar',
      ]) {
        _require(ui[name] is bool, 'Invalid User interface: $name');
      }
      _require(
        UiSettings.availableFonts.contains(ui['valueFont']) &&
            UiSettings.availableFonts.contains(ui['headingFont']),
        'Unsupported font',
      );
      _require(
        HeadingSize.values.any((size) => size.name == ui['maxHeading']),
        'Invalid heading size',
      );
      final usage = ui['formatUsage'] as Map<String, dynamic>;
      for (final dimension in usage.entries) {
        final known = Dimension.fromString(dimension.key);
        _require(known != null, 'Unknown preferred-unit dimension');
        for (final entry in (dimension.value as Map<String, dynamic>).entries) {
          _require(
            formattersFor(known).containsKey(entry.key) && _integer(entry.value, 0, 0x7fffffff),
            'Invalid preferred-unit usage',
          );
        }
      }
    }
    if (_sections.containsKey('network')) {
      final n = _sections['network'] as Map<String, dynamic>;
      _require(NetworkMode.values.any((mode) => mode.name == n['mode']), 'Invalid network mode');
      _require(
        n['address'] is String && InternetAddress.tryParse(n['address']) != null,
        'Invalid IP address',
      );
      _require(_integer(n['port'], 1, 65535), 'Invalid network port');
      _require(
        NetworkProtocol.values.any((protocol) => protocol.name == n['protocol']),
        'Unsupported protocol',
      );
      _require(
        n['requireChecksum'] is bool && n['defaultVariationEnabled'] is bool,
        'Invalid network flags',
      );
      _require(_integer(n['stalenessSeconds'], 1, 3600), 'Invalid data expiry');
      final variation = n['defaultVariationValue'];
      _require(
        variation is num && variation.isFinite && variation.abs() <= 180,
        'Invalid variation',
      );
    }
    if (_sections.containsKey('derived')) {
      final entries = _sections['derived'] as List;
      _require(entries.length <= 500, 'Too many calculated values');
      final names = <String>{};
      for (final spec in derived) {
        _require(
          spec.name.trim().isNotEmpty && names.add(spec.name),
          'Duplicate or empty calculated-value name',
        );
        final source = Source.fromString(spec.inputSource);
        final property = Property.values.asNameMap()[spec.inputElement];
        _require(
          source != null &&
              source != Source.derived &&
              source != Source.unset &&
              property != null &&
              property.sources.contains(source) &&
              property.dimension.derivationFriendly,
          'Unsupported input for calculated value ${spec.name}',
        );
        _require(
          formattersFor(property!.dimension)[spec.inputFormat] is SimpleSvdFormatter &&
              Operation.fromString(spec.operation) != null &&
              spec.operand.isFinite,
          'Invalid calculation for ${spec.name}',
        );
      }
    }
    if (_sections.containsKey('alarms')) {
      final a = _sections['alarms'] as Map<String, dynamic>;
      _require(
        a['notificationsEnabled'] is bool && _integer(a['silenceSeconds'], 0, 86400),
        'Invalid alarm options',
      );
      _require((a['definitions'] as List).length <= 500, 'Too many alarms');
      for (final alarm in alarms) {
        _require(
          Source.fromString(alarm.source)?.selectable == true &&
              AlarmLevel.values.any((level) => level.name == alarm.type) &&
              (alarm.min != null || alarm.max != null) &&
              (alarm.min?.isFinite ?? true) &&
              (alarm.max?.isFinite ?? true) &&
              (alarm.min == null || alarm.max == null || alarm.min! <= alarm.max!),
          'Invalid alarm definition',
        );
        _require(
          alarm.sound == null || AlarmSound.values.any((sound) => sound.name == alarm.sound),
          'Unknown alarm sound',
        );
        _require(
          alarm.averagingInterval == null ||
              StatsInterval.fromString(alarm.averagingInterval) != null,
          'Invalid alarm averaging interval',
        );
      }
    }
  }

  String summary(ConfigurationSection section) => switch (section) {
    ConfigurationSection.pages =>
      '${pages.length} pages: ${pages.map((page) => page.name).join(', ')}',
    ConfigurationSection.derived => '${derived.length} calculated values',
    ConfigurationSection.alarms =>
      '${alarms.length} alarms; notifications ${_sections['alarms']['notificationsEnabled'] ? 'on' : 'off'}',
    ConfigurationSection.network =>
      '${NetworkMode.values.byName(_sections['network']['mode']).description}, '
          'port ${_sections['network']['port']}; '
          '${NetworkProtocol.values.byName(_sections['network']['protocol']).description}'
          '${_sections['network']['mode'] == NetworkMode.tcpConnect.name ? ', ${_sections['network']['address']}' : ''}',
    ConfigurationSection.userInterface => section.description,
  };

  /// Check the resulting configuration, including references in retained pages/alarms.
  void validateSelection(
    Settings settings,
    Set<ConfigurationSection> selected, {
    required bool replacePages,
  }) {
    _require(
      selected.isNotEmpty && sections.containsAll(selected),
      'Select available configuration sections',
    );
    final values = selected.contains(ConfigurationSection.derived)
        ? derived
        : settings.derived.derivedDataSpecs.toList();
    final definitions = {for (final value in values) value.name: value};
    void checkReference(String source, String element) {
      if (source == Source.derived.name) {
        _require(
          definitions.containsKey(element),
          'Missing calculated value "$element". Include its definition or retain it on this tablet.',
        );
      }
    }

    if (selected.contains(ConfigurationSection.pages) ||
        selected.contains(ConfigurationSection.derived)) {
      final resultPages = [
        if (!selected.contains(ConfigurationSection.pages) || !replacePages)
          ...settings.pages.dataPageSpecs,
        if (selected.contains(ConfigurationSection.pages)) ...pages,
      ];
      _require(resultPages.length <= 100, 'The resulting configuration exceeds 100 pages');
      for (final page in resultPages) {
        for (final cell in [...page.cells, ...?page.windCells, ...?page.multiCells]) {
          checkReference(cell.source, cell.element);
        }
      }
    }
    if (selected.contains(ConfigurationSection.alarms) ||
        selected.contains(ConfigurationSection.derived)) {
      final resultAlarms = selected.contains(ConfigurationSection.alarms)
          ? alarms
          : settings.alarm.alarmSpecs;
      for (final alarm in resultAlarms) {
        checkReference(alarm.source, alarm.element);
        if (selected.contains(ConfigurationSection.alarms)) {
          final property = alarm.source == Source.derived.name
              ? Property.values.asNameMap()[definitions[alarm.element]?.inputElement]
              : Property.values.asNameMap()[alarm.element];
          final source = Source.fromString(alarm.source);
          _require(
            property != null && (source == Source.derived || property.sources.contains(source)),
            'Unknown alarm input ${alarm.element}',
          );
          _require(
            formattersFor(property!.dimension)[alarm.format] is NumericFormatter,
            'Invalid alarm units for ${alarm.element}',
          );
        }
      }
    }
  }

  void apply(Settings settings, Set<ConfigurationSection> selected, {required bool replacePages}) {
    validateSelection(settings, selected, replacePages: replacePages);
    // Apply definitions before consumers, network last so reception restarts once.
    if (selected.contains(ConfigurationSection.derived)) {
      settings.derived.replaceElements(derived);
    }
    if (selected.contains(ConfigurationSection.pages)) {
      settings.pages.importPages(pages, replace: replacePages);
    }
    if (selected.contains(ConfigurationSection.alarms)) {
      final a = _sections['alarms'];
      settings.alarm.replaceElements(alarms);
      settings.alarm.setNotificationsEnabled(a['notificationsEnabled']);
      settings.ui.setAlarmSilenceTime(
        a['silenceSeconds'] == 0 ? null : Duration(seconds: a['silenceSeconds']),
      );
    }
    if (selected.contains(ConfigurationSection.userInterface)) {
      final ui = _sections['userInterface'];
      settings.ui.setNightMode(ui['nightMode']);
      settings.ui.setDarkTheme(ui['darkTheme']);
      settings.ui.setFonts(valueFont: ui['valueFont'], headingFont: ui['headingFont']);
      settings.ui.setMaxHeading(HeadingSize.values.byName(ui['maxHeading']));
      settings.ui.setKeepScreenAwake(ui['keepScreenAwake']);
      settings.ui.setSystemBars(status: ui['showStatusBar'], navigation: ui['showNavigationBar']);
      settings.formatPreferences.importUsage(ui['formatUsage']);
    }
    if (selected.contains(ConfigurationSection.network)) {
      final n = _sections['network'];
      settings.network.set(
        mode: NetworkMode.values.byName(n['mode']),
        ipAddress: InternetAddress(n['address']),
        port: n['port'],
        protocol: NetworkProtocol.values.byName(n['protocol']),
        requireChecksum: n['requireChecksum'],
        staleness: Duration(seconds: n['stalenessSeconds']),
        defaultVariationEnabled: n['defaultVariationEnabled'],
        defaultVariationValue: (n['defaultVariationValue'] as num).toDouble(),
      );
    }
  }
}
