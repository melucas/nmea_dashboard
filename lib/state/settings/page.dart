// Copyright Jody M Sankey 2022
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:nmea_dashboard/state/settings/clipboard.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _log = Logger('PageSettings');

Future<String> _getDefaultPages() async {
  return await rootBundle.loadString('assets/default_pages.json');
}

/// Settings for the data pages and their contents, notifies when the
/// set of pages changes. Each page notifies when it changes.
class PageSettings with ChangeNotifier {
  static const String _prefKey = 'page_v1';
  final SharedPreferences _prefs;
  final Map<SpecKey, DataPageSpec> _dataPageSpecs = {};
  SpecKey? _selectedPageKey;

  /// Creates a settings page from the supplied prefs, or from defaults if
  /// the shared prefs are missing or invalid.
  PageSettings(this._prefs, String defaultJson) {
    final stored = prefJson(_prefs, _prefKey, _log);
    final legacyDamping = _prefs.getInt('ui_wind_damping_seconds');
    // Migrate the short-lived global setting only for existing saved wind pages.
    if (legacyDamping != null && stored is List) {
      for (final page in stored) {
        if (page is Map<String, dynamic> &&
            ['wind', 'multiWind', 'windReadouts'].contains(page['layout'])) {
          page.putIfAbsent('windDampingSeconds', () => legacyDamping);
        }
      }
    }
    if (!_useJson(stored, 'shared preferences')) {
      _useJson(decodeJson(defaultJson, 'default pages', _log), 'defaults');
    }
    if (legacyDamping != null) {
      _prefs.setString(_prefKey, toJson()).then((_) => _prefs.remove('ui_wind_damping_seconds'));
    }
  }

  /// The index of the page that should be displayed by default; either the
  /// newest created page or the last selected.
  int? get selectedPageIndex {
    int idx = 0;
    for (final pageKey in visiblePageSpecs.map((page) => page.key)) {
      if (pageKey == _selectedPageKey) {
        return idx;
      }
      idx++;
    }
    return null;
  }

  /// Records selection of a page on some top level UI.
  void selectPage(int index) {
    _selectedPageKey = visiblePageSpecs.elementAt(index).key;
  }

  /// An iterator over the pages in order.
  Iterable<DataPageSpec> get dataPageSpecs => _dataPageSpecs.values;

  Iterable<DataPageSpec> get visiblePageSpecs =>
      _dataPageSpecs.values.where((page) => page.visible);
  int get startupPageIndex {
    final index = visiblePageSpecs.toList().indexWhere((page) => page.startup);
    return index < 0 ? 0 : index;
  }

  bool setPageVisible(SpecKey key, bool visible) {
    final page = _dataPageSpecs[key];
    if (page == null || (!visible && page.visible && visiblePageSpecs.length <= 1)) {
      return false;
    }
    page.visible = visible;
    if (!visible) {
      page.startup = false;
    }
    _save();
    notifyListeners();
    return true;
  }

  void setStartupPage(SpecKey key) {
    if (!_dataPageSpecs.containsKey(key)) {
      return;
    }
    for (final page in _dataPageSpecs.values) {
      page.startup = page.key == key;
    }
    _dataPageSpecs[key]!.visible = true;
    _save();
    notifyListeners();
  }

  void _ensureVisible() {
    if (_dataPageSpecs.isNotEmpty && visiblePageSpecs.isEmpty) {
      _dataPageSpecs.values.first.visible = true;
    }
  }

  String exportFile() => const JsonEncoder.withIndent('  ').convert({
    'format': 'nmea-dashboard-pages',
    'version': 1,
    'pages': _dataPageSpecs.values.map((page) => page.toJson()).toList(),
  });

  /// Decode completely before changing preferences; legacy clipboard JSON is accepted.
  static List<DataPageSpec> parseFile(String text) {
    if (utf8.encode(text).length > 2 * 1024 * 1024) {
      throw const FormatException('Page file exceeds 2 MB');
    }
    final decoded = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
    Object? entries;
    if (decoded is Map<String, dynamic> && decoded['format'] == 'nmea-dashboard-pages') {
      if (decoded['version'] != 1) {
        throw const FormatException('Unsupported page-file version');
      }
      entries = decoded['pages'];
    } else if (decoded is Map<String, dynamic> && decoded['kind'] == 'pages') {
      entries = decoded['data'];
    } else if (decoded is List) {
      entries = decoded;
    } else {
      throw const FormatException('Not an NMEA Dashboard page file');
    }
    if (entries is! List || entries.isEmpty || entries.length > 100) {
      throw const FormatException('Page file must contain 1 to 100 pages');
    }
    try {
      final result = <DataPageSpec>[];
      for (final entry in entries) {
        if (entry is! Map<String, dynamic>) {
          throw const FormatException('Invalid page definition');
        }
        final page = DataPageSpec.fromJson(entry);
        if (!['grid', 'wind', 'multiWind', 'windReadouts', 'pilot'].contains(page.layout) ||
            (page.layout == 'grid' && page.cells.isEmpty) ||
            page.cells.length > 64 ||
            (page.windCells?.length ?? 0) > 32 ||
            (page.multiCells?.length ?? 0) > 16) {
          throw const FormatException('Unsupported page layout or cell count');
        }
        result.add(page);
      }
      if (!result.any((page) => page.visible) ||
          result.where((page) => page.startup).length > 1 ||
          result.any((page) => page.startup && !page.visible)) {
        throw const FormatException('Page visibility/startup configuration is invalid');
      }
      return result;
    } on TypeError {
      throw const FormatException('Invalid page fields');
    }
  }

  void importPages(List<DataPageSpec> pages, {required bool replace}) {
    // Clone to prevent shared keys/objects even when importing twice.
    final copies = pages.map((page) => DataPageSpec.fromJson(page.toJson())).toList();
    if (!replace) {
      for (final copy in copies) {
        copy.startup = false;
      }
    }
    replacePages(replace ? copies : [...dataPageSpecs, ...copies]);
    _selectedPageKey = null;
  }

  /// Returns a page by its key.
  DataPageSpec? lookupByKey(SpecKey pageKey) {
    return _dataPageSpecs[pageKey];
  }

  /// Replaces the current set of pages with the defaults.
  void useDefaults() async {
    _useJson(decodeJson(await _getDefaultPages(), 'default pages', _log), 'defaults');
    _save();
    _selectedPageKey = null;
    notifyListeners();
  }

  /// Replaces the current set of pages with pages from clipboard text, making no changes if the
  /// text is not valid or if dryRun is true. Returns true on success.
  bool useClipboard(String text, {bool dryRun = false}) {
    final pageSpecs = validateJsonList(
      clipboardData(text, ClipboardKind.pages),
      (p) => DataPageSpec.fromJson(p),
      'pages clipboard',
      _log,
      minimumLength: 1,
    );
    if (pageSpecs == null) {
      return false;
    } else if (!dryRun) {
      _usePages(pageSpecs, 'clipboard');
      _save();
      _selectedPageKey = null;
      notifyListeners();
    }
    return true;
  }

  /// Returns clipboard text containing the configuration of all pages.
  String toClipboard() {
    return encodeClipboard(ClipboardKind.pages, _dataPageSpecs.values.toList());
  }

  /// Returns clipboard text containing the configuration of a single page.
  static String pageToClipboard(DataPageSpec pageSpec) {
    return encodeClipboard(ClipboardKind.page, pageSpec);
  }

  /// Returns a new page spec from clipboard text, or null if the text is not valid.
  static DataPageSpec? pageFromClipboard(String text) {
    return validateJsonObject(
      clipboardData(text, ClipboardKind.page),
      (p) => DataPageSpec.fromJson(p),
      'page clipboard',
      _log,
    );
  }

  /// Returns clipboard text containing the configuration of a single cell.
  static String cellToClipboard(DataCellSpec cellSpec) {
    return encodeClipboard(ClipboardKind.cell, cellSpec);
  }

  /// Returns a new cell spec from clipboard text, or null if the text is not valid.
  static DataCellSpec? cellFromClipboard(String text) {
    return validateJsonObject(
      clipboardData(text, ClipboardKind.cell),
      (c) => DataCellSpec.fromJson(c),
      'cell clipboard',
      _log,
    );
  }

  /// Replaces the current set of pages with the supplied specifications.
  void replacePages(Iterable<DataPageSpec> pageSpecs) {
    _dataPageSpecs.clear();
    for (final pageSpec in pageSpecs) {
      _dataPageSpecs[pageSpec.key] = pageSpec;
    }
    _save();
    notifyListeners();
  }

  /// Adds or replaces the supplied specification in the current set of pages.
  void setPage(DataPageSpec pageSpec) {
    // Update most recently selected if we don't already have this key.
    if (!_dataPageSpecs.containsKey(pageSpec.key)) {
      _selectedPageKey = pageSpec.key;
    }
    if (pageSpec.startup) {
      for (final other in _dataPageSpecs.values) {
        if (other.key != pageSpec.key) {
          other.startup = false;
        }
      }
      pageSpec.visible = true;
    }
    _dataPageSpecs[pageSpec.key] = pageSpec;
    _save();
    notifyListeners();
  }

  /// Deletes the supplied specification from current set of pages.
  void removePage(DataPageSpec pageSpec) {
    _dataPageSpecs.remove(pageSpec.key);
    _save();
    notifyListeners();
  }

  /// Saves the first edit of a previously fixed stacked reading.
  void updateMultiCell(SpecKey pageKey, int index, DataCellSpec cellSpec) {
    final page = _dataPageSpecs[pageKey];
    if (page != null) {
      page.updateMultiCell(index, cellSpec);
      _save();
    }
  }

  /// Swaps only this page's stacked reading definitions and persists their order.
  void swapMultiCells(SpecKey pageKey) {
    final page = _dataPageSpecs[pageKey];
    if (page != null && page.layout == 'multiWind') {
      page.swapMultiCells();
      _save();
    }
  }

  /// Updates the supplied cell specification using its key.
  void updateCell(DataCellSpec cellSpec) {
    for (final page in _dataPageSpecs.values) {
      if (page.containsCell(cellSpec.key)) {
        page.updateCell(cellSpec);
        _save();
        return;
      }
    }
    _log.warning('Could not find page to update ${cellSpec.key}');
  }

  /// Returns a json string containing the configuration of all pages.
  String toJson() {
    final jsonIterator = _dataPageSpecs.values.toList();
    return json.encode(jsonIterator);
  }

  /// Overwrites all data with pages from decoded json, making no changes if
  /// the json is not valid. Returns true on success.
  bool _useJson(Object? decodedJson, String source) {
    // Use the helper function to convert to a list of bare specs
    final pageSpecs = validateJsonList(
      decodedJson,
      (p) => DataPageSpec.fromJson(p),
      'page settings',
      _log,
      minimumLength: 1,
    );
    if (pageSpecs == null) {
      return false;
    }
    _usePages(pageSpecs, source);
    return true;
  }

  /// Replaces the map of pages with the supplied specs.
  void _usePages(List<DataPageSpec> pageSpecs, String source) {
    _dataPageSpecs.clear();
    for (final spec in pageSpecs) {
      _dataPageSpecs[spec.key] = spec;
    }
    _ensureVisible();
    _log.info('Loaded ${pageSpecs.length} pages from $source');
  }

  /// Saves the configuration of all data pages into shared prefs.
  void _save() {
    _ensureVisible();
    _prefs.setString(_prefKey, toJson());
  }
}
