// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/common.dart';
import 'package:nmea_dashboard/state/settings/configuration_file.dart';
import 'package:nmea_dashboard/ui/forms/abstract.dart';
import 'package:provider/provider.dart';

class ConfigurationFilesButton extends StatefulWidget {
  const ConfigurationFilesButton({super.key});
  @override
  State<ConfigurationFilesButton> createState() => _ConfigurationFilesButtonState();
}

class _ConfigurationFilesButtonState extends State<ConfigurationFilesButton> {
  bool _busy = false;

  Future<void> _run(bool exporting) async {
    setState(() {
      _busy = true;
    });
    try {
      final settings = context.read<Settings>();
      ConfigurationFile? file;
      if (!exporting) {
        final text = await DeviceServices.openConfiguration();
        if (text == null || !mounted) {
          return;
        }
        file = ConfigurationFile.parse(text);
      }
      if (!mounted) {
        return;
      }
      final selection = await showDialog<_Selection>(
        context: context,
        builder: (_) => _ConfigurationSelection(settings: settings, file: file),
      );
      if (selection == null || !mounted) {
        return;
      }
      if (exporting) {
        final snapshot = ConfigurationFile.capture(settings, selection.sections);
        final saved = await DeviceServices.saveText(
          'NMEA_Dashboard_Configuration.json',
          snapshot.toText(),
        );
        if (saved && mounted) {
          showSnackBar(ScaffoldMessenger.of(context), 'Configuration exported');
        }
      } else {
        file!.validateSelection(settings, selection.sections, replacePages: selection.replacePages);
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Apply imported configuration?'),
            content: SingleChildScrollView(
              child: Text(
                [
                  for (final section in ConfigurationSection.values)
                    if (selection.sections.contains(section))
                      '${section.title}: ${file!.summary(section)}',
                  if (selection.sections.contains(ConfigurationSection.pages))
                    selection.replacePages
                        ? 'Replace all existing pages.'
                        : 'Add the imported pages.',
                  'Other selected sections replace their current settings. Unselected sections stay unchanged.',
                  if (selection.sections.contains(ConfigurationSection.network))
                    'The data connection will restart with the imported network settings.',
                ].join('\n\n'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Import'),
              ),
            ],
          ),
        );
        if (confirmed == true && mounted) {
          file.apply(settings, selection.sections, replacePages: selection.replacePages);
          showSnackBar(ScaffoldMessenger.of(context), 'Configuration imported');
        }
      }
    } catch (error) {
      if (mounted) {
        showSnackBar(ScaffoldMessenger.of(context), 'File operation failed: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<bool>(
    tooltip: 'Configuration files',
    enabled: !_busy,
    icon: const Icon(Icons.folder_open_outlined),
    onSelected: _run,
    itemBuilder: (_) => [
      const PopupMenuItem(value: true, child: Text('Export configuration')),
      const PopupMenuItem(value: false, child: Text('Import configuration')),
    ],
  );
}

class _Selection {
  final Set<ConfigurationSection> sections;
  final bool replacePages;
  _Selection(this.sections, this.replacePages);
}

class _ConfigurationSelection extends StatefulWidget {
  final Settings settings;
  final ConfigurationFile? file;
  const _ConfigurationSelection({required this.settings, this.file});
  @override
  State<_ConfigurationSelection> createState() => _ConfigurationSelectionState();
}

class _ConfigurationSelectionState extends State<_ConfigurationSelection> {
  late final Set<ConfigurationSection> _available =
      widget.file?.sections ?? ConfigurationSection.values.toSet();
  late final Set<ConfigurationSection> _selected = {..._available};
  bool _replacePages = true;

  String? get _error {
    if (_selected.isEmpty) {
      return 'Select at least one section.';
    }
    if (widget.file != null) {
      try {
        widget.file!.validateSelection(widget.settings, _selected, replacePages: _replacePages);
      } on FormatException catch (error) {
        return error.message;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.file == null ? 'Export configuration' : 'Import configuration'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.file == null
                  ? 'Choose what to include in the file.'
                  : 'Choose what to apply to this tablet.',
            ),
            CheckboxListTile(
              title: const Text('Select all'),
              controlAffinity: ListTileControlAffinity.leading,
              value: _selected.length == _available.length,
              onChanged: (value) => setState(() {
                _selected.clear();
                if (value == true) {
                  _selected.addAll(_available);
                }
              }),
            ),
            for (final section in ConfigurationSection.values)
              if (_available.contains(section))
                CheckboxListTile(
                  title: Text(section.title),
                  subtitle: Text(widget.file?.summary(section) ?? section.description),
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _selected.contains(section),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      _selected.add(section);
                    } else {
                      _selected.remove(section);
                    }
                  }),
                ),
            if (widget.file != null && _selected.contains(ConfigurationSection.pages))
              DropdownButtonFormField<bool>(
                decoration: const InputDecoration(labelText: 'Imported pages'),
                initialValue: _replacePages,
                items: const [
                  DropdownMenuItem(value: true, child: Text('Replace all pages')),
                  DropdownMenuItem(value: false, child: Text('Add pages')),
                ],
                onChanged: (value) => setState(() {
                  _replacePages = value ?? true;
                }),
              ),
            const SizedBox(height: 12),
            const Text(
              'Recordings, measurement history and temporary Pilot state are not included.',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: _error == null
            ? () => Navigator.pop(context, _Selection({..._selected}, _replacePages))
            : null,
        child: Text(widget.file == null ? 'Export' : 'Continue'),
      ),
    ],
  );
}
