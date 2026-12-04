// Copyright Jody M Sankey 2022
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';

import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/settings/clipboard.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/ui/forms/abstract.dart';

/// The initial spec for freshly created cells.
DataCellSpec _createCellSpec() {
  return DataCellSpec(Source.unset.name, '', CellType.current.name, '');
}

/// The initial spec for a freshly created page.
DataPageSpec _createPageSpec() {
  return DataPageSpec('', List.generate(8, (_) => _createCellSpec()));
}

/// A function called on successful creation of a DataPageSpec.
typedef CreatePageSpecFunction = void Function(DataPageSpec spec);

/// A form that lets the user edit a single page. Defined as a StatelessWidget to share
/// a form key between the clipboard buttons and the Form.
class EditPagePage extends StatelessWidget {
  final DataPageSpec pageSpec;
  final CreatePageSpecFunction onCreate;
  final _formKey = GlobalKey<_EditPageFormState>();

  EditPagePage({DataPageSpec? pageSpec, required this.onCreate, super.key})
    : pageSpec = pageSpec ?? _createPageSpec();

  @override
  Widget build(BuildContext context) {
    return StatefulFormPage(
      title: 'Edit page',
      actions: [
        CopyButton(kind: ClipboardKind.page, getText: (_) => _formKey.currentState?.clipboardText),
        PasteButton(
          kind: ClipboardKind.page,
          isValid: (_, text) => PageSettings.pageFromClipboard(text) != null,
          onPaste: (_, text) => _formKey.currentState?.paste(text),
        ),
        const HelpButton('edit_page.md'),
      ],
      child: _EditPageForm(pageSpec, onCreate, key: _formKey),
    );
  }
}

class _EditPageForm extends StatefulWidget {
  final CreatePageSpecFunction _onCreate;
  final DataPageSpec _pageSpec;

  const _EditPageForm(this._pageSpec, this._onCreate, {super.key});

  @override
  State<_EditPageForm> createState() => _EditPageFormState();
}

class _EditPageFormState extends StatefulFormState<_EditPageForm> {
  late String _name;
  late String _layout;
  late bool _visible;
  late bool _startup;
  late int _size;
  late List<DataCellSpec> _cells;
  MultiWindSpec? _multiWind;
  String? _windCenter;
  late WindDamping _windDamping;
  late bool _showWaypointName;
  String? _windBar;
  double? _crossTrackScaleMeters;
  int? _windLeftRows;
  List<DataCellSpec>? _windCells;
  List<DataCellSpec>? _multiCells;
  NavigationSpec? _navigation;
  // Incremented on each paste to force all fields to rebuild from the new state.
  int _pasteCount = 0;

  @override
  void initState() {
    _name = widget._pageSpec.name;
    _layout = widget._pageSpec.layout;
    _visible = widget._pageSpec.visible;
    _startup = widget._pageSpec.startup;
    _size = widget._pageSpec.cells.length;
    _cells = widget._pageSpec.cells;
    _multiWind = widget._pageSpec.multiWind;
    _windCenter = widget._pageSpec.windCenter;
    _windDamping = WindDamping.fromSeconds(widget._pageSpec.windDampingSeconds);
    _showWaypointName = widget._pageSpec.showWaypointName ?? false;
    _windBar = widget._pageSpec.windBar;
    _crossTrackScaleMeters = widget._pageSpec.crossTrackScaleMeters;
    _windLeftRows = widget._pageSpec.windLeftRows;
    _windCells = widget._pageSpec.windCells;
    _multiCells = widget._pageSpec.multiCells;
    _navigation = widget._pageSpec.navigation;
    super.initState();
  }

  // Returns the cells, truncated or grown with empty cells to match the current size.
  List<DataCellSpec> _resizedCells() {
    if (_size < _cells.length) {
      // Truncate the existing list.
      return _cells.sublist(0, _size);
    } else {
      // Grow the existing list with empty cells.
      return _cells + List.generate(_size - _cells.length, (_) => _createCellSpec());
    }
  }

  /// Returns clipboard text for the current form contents, or null if the form is not valid.
  String? get clipboardText {
    if (!formKey.currentState!.validate()) {
      return null;
    }
    formKey.currentState!.save();
    return PageSettings.pageToClipboard(
      DataPageSpec(
        _name,
        _resizedCells(),
        layout: _layout,
        visible: _visible,
        startup: _startup,
        multiWind: _savedMultiWind,
        windCenter: _windCenter,
        windDampingSeconds: _windDamping.response.inSeconds,
        showWaypointName: _showWaypointName ? true : null,
        windBar: _windBar,
        crossTrackScaleMeters: _crossTrackScaleMeters,
        windCells: _windCells,
        windLeftRows: _windLeftRows,
        multiCells: _multiCells,
        navigation: _navigation,
      ),
    );
  }

  /// Replaces the form contents with a page from clipboard text, returning an error message if
  /// the page could not be used.
  String? paste(String text) {
    final spec = PageSettings.pageFromClipboard(text);
    if (spec == null) {
      return 'Clipboard does not contain valid page definition json';
    }
    setState(() {
      _name = spec.name;
      _layout = spec.layout;
      _visible = spec.visible;
      _startup = spec.startup;
      _size = spec.cells.length;
      _cells = spec.cells;
      _multiWind = spec.multiWind;
      _windCenter = spec.windCenter;
      _windDamping = WindDamping.fromSeconds(spec.windDampingSeconds);
      _showWaypointName = spec.showWaypointName ?? false;
      _windBar = spec.windBar;
      _crossTrackScaleMeters = spec.crossTrackScaleMeters;
      _windLeftRows = spec.windLeftRows;
      _windCells = spec.windCells;
      _multiCells = spec.multiCells;
      _navigation = spec.navigation;
      _pasteCount++;
    });
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              key: ValueKey(_pasteCount),
              children: [
                _buildNameField(),
                _buildLayoutField(),
                if (_layout != 'wind' &&
                    _layout != 'multiWind' &&
                    _layout != 'windReadouts' &&
                    _layout != 'pilot')
                  _buildSizeField(),
                if (_layout == 'multiWind') ..._buildMultiWindFields(),
                if (_layout == 'windReadouts' && _navigation != null)
                  buildSwitch(
                    label: 'Show COG marker',
                    initialValue: _navigation!.showCog,
                    onChanged: (value) {
                      setState(() {
                        _navigation = NavigationSpec(showCog: value);
                      });
                    },
                  ),
                if (_layout == 'windReadouts')
                  buildDropdownBox<int>(
                    label: 'Left-side readouts',
                    items: [
                      DropdownEntry(value: 4, text: 'Four'),
                      DropdownEntry(value: 6, text: 'Six'),
                    ],
                    initialValue: _windLeftRows == 6 ? 6 : 4,
                    onChanged: (value) {
                      setState(() {
                        _windLeftRows = value == 6 ? 6 : null;
                      });
                    },
                  ),
                if (_layout == 'wind' || _layout == 'multiWind' || _layout == 'windReadouts')
                  buildDropdownBox<String>(
                    label: 'Wind centre value',
                    items: [
                      DropdownEntry(value: 'apparentWindSpeed', text: 'Apparent wind speed (AWS)'),
                      DropdownEntry(value: 'trueWindSpeed', text: 'True wind speed (TWS)'),
                    ],
                    initialValue: _windCenter == 'trueWindSpeed'
                        ? 'trueWindSpeed'
                        : 'apparentWindSpeed',
                    onChanged: (value) {
                      setState(() {
                        _windCenter = value;
                      });
                    },
                  ),
                if (_layout == 'wind' || _layout == 'multiWind' || _layout == 'windReadouts')
                  buildDropdownBox<WindDamping>(
                    label: 'Wind damping',
                    items: WindDamping.values
                        .map((value) => DropdownEntry(value: value, text: value.description))
                        .toList(),
                    initialValue: _windDamping,
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          _windDamping = value;
                        });
                      }
                    },
                  ),
                if (_layout == 'wind' || _layout == 'multiWind' || _layout == 'windReadouts') ...[
                  buildSwitch(
                    label: 'Show waypoint name',
                    initialValue: _showWaypointName,
                    onChanged: (value) {
                      setState(() {
                        _showWaypointName = value;
                      });
                    },
                  ),
                  buildDropdownBox<String>(
                    label: 'Bottom bar',
                    items: [
                      DropdownEntry(value: 'off', text: 'Off'),
                      DropdownEntry(value: 'rudder', text: 'Rudder angle'),
                      DropdownEntry(value: 'crossTrack', text: 'Cross-track error'),
                    ],
                    initialValue: ['rudder', 'crossTrack'].contains(_windBar) ? _windBar : 'off',
                    onChanged: (value) {
                      setState(() {
                        _windBar = value == 'off' ? null : value;
                      });
                    },
                  ),
                  if (_windBar == 'crossTrack')
                    buildDropdownBox<double>(
                      label: 'Cross-track full scale (each side)',
                      items: [
                        DropdownEntry(value: 50.0, text: '50 m'),
                        DropdownEntry(value: 100.0, text: '100 m'),
                        DropdownEntry(value: 185.2, text: '0.1 nautical mile'),
                      ],
                      initialValue: [50.0, 100.0, 185.2].contains(_crossTrackScaleMeters)
                          ? _crossTrackScaleMeters
                          : 50.0,
                      onChanged: (value) {
                        setState(() {
                          _crossTrackScaleMeters = value;
                        });
                      },
                    ),
                ],
                if (_layout == 'wind' || _layout == 'multiWind' || _layout == 'windReadouts')
                  const Text(
                    'Instruments use live network data. Grid cells are retained when switching layouts.',
                  ),
              ],
            ),
          ),
          buildSaveButton(
            postSaver: () {
              // Call the function we were told to call, keeping the original page key.
              widget._onCreate(
                DataPageSpec(
                  _name,
                  _resizedCells(),
                  layout: _layout,
                  visible: _visible,
                  startup: _startup,
                  multiWind: _savedMultiWind,
                  windCenter: _windCenter,
                  windDampingSeconds: _windDamping.response.inSeconds,
                  showWaypointName: _showWaypointName ? true : null,
                  windBar: _windBar,
                  crossTrackScaleMeters: _crossTrackScaleMeters,
                  windCells: _windCells,
                  windLeftRows: _windLeftRows,
                  multiCells: _multiCells,
                  navigation: _navigation,
                  key: widget._pageSpec.key,
                ),
              );
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNameField() {
    return buildTextField(
      label: 'Page name',
      initialValue: _name,
      alphabet: Alphabet.any,
      maxLength: 20,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Name must not be empty';
        }
        return null;
      },
      onSaved: (value) {
        if (value != null) {
          _name = value;
        }
      },
    );
  }

  Widget _buildSizeField() {
    return buildTextField(
      label: 'Cell count',
      initialValue: _size.toString(),
      alphabet: Alphabet.integer,
      maxLength: 2,
      validator: (value) {
        final number = int.tryParse(value ?? '');
        if (number == null || number < 1 || number > 64) {
          return 'Count must be between 1 and 65';
        }
        return null;
      },
      onSaved: (value) {
        if (value != null) {
          _size = int.parse(value);
        }
      },
    );
  }

  Widget _buildLayoutField() {
    return buildDropdownBox<String>(
      label: 'Layout',
      items: [
        DropdownEntry(value: 'grid', text: 'Grid'),
        DropdownEntry(value: 'wind', text: 'Wind'),
        DropdownEntry(value: 'windReadouts', text: 'Wind + side readouts'),
        DropdownEntry(value: 'pilot', text: 'Pilot status'),
        DropdownEntry(value: 'multiWind', text: 'Speed/depth + Wind'),
        if (_layout != 'grid' &&
            _layout != 'wind' &&
            _layout != 'multiWind' &&
            _layout != 'windReadouts' &&
            _layout != 'pilot')
          DropdownEntry(value: _layout, text: _layout),
      ],
      initialValue: _layout,
      onChanged: (value) {
        if (value != null) {
          setState(() => _layout = value);
        }
      },
    );
  }

  MultiWindSpec? get _savedMultiWind =>
      _multiWind ?? (_layout == 'multiWind' ? const MultiWindSpec() : null);

  void _updateMultiWind({
    bool? depthOnTop,
    String? speedFormat,
    String? depthFormat,
    bool? depthWithOffset,
  }) {
    final current = _multiWind ?? const MultiWindSpec();
    setState(() {
      _multiWind = MultiWindSpec(
        depthOnTop: depthOnTop ?? current.depthOnTop,
        speedFormat: speedFormat ?? current.speedFormat,
        depthFormat: depthFormat ?? current.depthFormat,
        depthWithOffset: depthWithOffset ?? current.depthWithOffset,
      );
    });
  }

  List<Widget> _buildMultiWindFields() {
    final options = _multiWind ?? const MultiWindSpec();
    if (_multiCells != null) {
      return [
        buildDropdownBox<bool>(
          label: 'Top value',
          items: [
            DropdownEntry(value: false, text: 'First reading'),
            DropdownEntry(value: true, text: 'Second reading'),
          ],
          initialValue: options.depthOnTop,
          onChanged: (value) => _updateMultiWind(depthOnTop: value),
        ),
        const Text('Long press either stacked reading to choose its data, units and averaging.'),
      ];
    }
    final speedFormats = formattersFor(Dimension.speed);
    final depthFormats = formattersFor(Dimension.depth);
    return [
      buildDropdownBox<bool>(
        label: 'Top value',
        items: [
          DropdownEntry(value: false, text: 'Boat speed'),
          DropdownEntry(value: true, text: 'Depth'),
        ],
        initialValue: options.depthOnTop,
        onChanged: (value) => _updateMultiWind(depthOnTop: value),
      ),
      buildDropdownBox<String>(
        label: 'Boat speed units',
        items: speedFormats.entries
            .map((entry) => DropdownEntry(value: entry.key, text: entry.value.longName))
            .toList(),
        initialValue: speedFormats.containsKey(options.speedFormat) ? options.speedFormat : 'knots',
        onChanged: (value) => _updateMultiWind(speedFormat: value),
      ),
      buildDropdownBox<String>(
        label: 'Depth units',
        items: depthFormats.entries
            .map((entry) => DropdownEntry(value: entry.key, text: entry.value.longName))
            .toList(),
        initialValue: depthFormats.containsKey(options.depthFormat)
            ? options.depthFormat
            : 'meters',
        onChanged: (value) => _updateMultiWind(depthFormat: value),
      ),
      buildDropdownBox<bool>(
        label: 'Depth reference',
        items: [
          DropdownEntry(value: false, text: 'Below transducer'),
          DropdownEntry(value: true, text: 'Network offset'),
        ],
        initialValue: options.depthWithOffset,
        onChanged: (value) => _updateMultiWind(depthWithOffset: value),
      ),
      const Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Text(
          'Network offset uses the offset already supplied with depth. '
          'Confirm whether it represents keel or waterline on your instruments. Wind speeds use knots.',
        ),
      ),
    ];
  }
}
