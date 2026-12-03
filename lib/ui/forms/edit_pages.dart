// Copyright Jody M Sankey 2022
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/clipboard.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/page_templates.dart';
import 'package:provider/provider.dart';

import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/ui/forms/abstract.dart';
import 'package:nmea_dashboard/ui/forms/edit_page.dart';

/// A form that lets the user edit the list of pages.
class EditPagesPage extends StatelessFormPage {
  EditPagesPage({super.key})
    : super(
        title: 'Edit pages',
        actions: [
          CopyButton(
            kind: ClipboardKind.pages,
            getText: (context) => Provider.of<PageSettings>(context, listen: false).toClipboard(),
          ),
          PasteButton(
            kind: ClipboardKind.pages,
            isValid: (context, text) =>
                Provider.of<PageSettings>(context, listen: false).useClipboard(text, dryRun: true),
            onPaste: (context, text) {
              Provider.of<PageSettings>(context, listen: false).useClipboard(text);
              return null;
            },
            confirmTitle: 'Load pages from clipboard?',
            confirmContent:
                'Do you want to replace all pages and contents '
                'with the clipboard data? This action cannot be undone.',
          ),
          _PageFilesButton(),
          _ResetButton(),
          const HelpButton('edit_pages.md'),
        ],
        content: _EditPagesContent(),
      );
}

class _PageFilesButton extends StatefulWidget {
  @override
  State<_PageFilesButton> createState() => _PageFilesButtonState();
}

class _PageFilesButtonState extends State<_PageFilesButton> {
  bool _busy = false;
  Future<void> _run(bool exporting) async {
    setState(() {
      _busy = true;
    });
    final settings = context.read<PageSettings>();
    try {
      if (exporting) {
        final saved = await DeviceServices.saveText(
          'NMEA_Dashboard_Pages.json',
          settings.exportFile(),
        );
        if (saved && mounted) {
          showSnackBar(ScaffoldMessenger.of(context), 'Page file exported');
        }
      } else {
        final text = await DeviceServices.openPages();
        if (text == null || !mounted) {
          return;
        }
        final pages = PageSettings.parseFile(text);
        final replace = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Import ${pages.length} pages?'),
            content: SingleChildScrollView(
              child: Text(
                '${pages.map((p) => p.name).join('\n')}\n\n'
                'Pages, labels, units and page options only. Network, fonts, alarms and derived definitions are not included.',
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Add pages'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace all pages'),
              ),
            ],
          ),
        );
        if (replace != null && mounted) {
          settings.importPages(pages, replace: replace);
          showSnackBar(ScaffoldMessenger.of(context), 'Imported ${pages.length} pages');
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
    tooltip: 'Page files',
    enabled: !_busy,
    icon: const Icon(Icons.folder_open_outlined),
    onSelected: _run,
    itemBuilder: (_) => [
      const PopupMenuItem(value: true, child: Text('Export pages to JSON')),
      const PopupMenuItem(value: false, child: Text('Import pages from JSON')),
    ],
  );
}

class _ResetButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<PageSettings>(context);
    final sm = ScaffoldMessenger.of(context);
    return IconButton(
      icon: const Icon(Icons.settings_backup_restore_outlined),
      onPressed: () => showDialog(
        context: context,
        builder: (context) => buildConfirmationDialog(
          context: context,
          title: 'Reset to default?',
          content:
              'Do you want to replace all pages and contents '
              'with the defaults? This action cannot be undone.',
          onPressed: () {
            settings.useDefaults();
            showSnackBar(sm, 'Reset page definitions to default');
          },
        ),
      ),
    );
  }
}

class _EditPagesContent extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Form(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            // Need an intermediate `Material` between the form and the
            // list tiles so the tile background renders correctly (see
            // the `ListTile` documentation).
            child: Material(
              child: Consumer<PageSettings>(
                builder: (context, settings, child) => _buildReorderableList(context, settings),
              ),
            ),
          ),
          buildCloseButton(context),
        ],
      ),
    );
  }

  Widget _buildReorderableList(BuildContext context, PageSettings settings) {
    List<Widget> tiles = [];
    for (final pageSpec in settings.dataPageSpecs) {
      tiles.add(_buildPageTile(context, settings, pageSpec, tiles.length));
    }
    return ReorderableListView(
      buildDefaultDragHandles: false,
      onReorderItem: (oldIndex, newIndex) {
        List<DataPageSpec> specs = settings.dataPageSpecs.toList();
        final moved = specs.removeAt(oldIndex);
        specs.insert(newIndex, moved);
        settings.replacePages(specs);
      },
      footer: Column(
        children: [
          _buildAddPageTile(context, settings),
          buildStaticTile(
            context: context,
            title: 'Add from template',
            icon: const Icon(Icons.dashboard_customize_outlined),
            onTap: () async {
              final template = await showDialog<PageTemplate>(
                context: context,
                builder: (context) => SimpleDialog(
                  title: const Text('Add from template'),
                  children: [
                    for (final template in PageTemplate.values)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, template),
                        child: ListTile(
                          title: Text(template.title),
                          subtitle: Text(template.description),
                        ),
                      ),
                  ],
                ),
              );
              if (template != null && context.mounted) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) =>
                        EditPagePage(pageSpec: template.createPage(), onCreate: settings.setPage),
                  ),
                );
              }
            },
          ),
        ],
      ),
      children: tiles,
    );
  }

  Widget _buildPageTile(BuildContext context, PageSettings settings, DataPageSpec spec, int index) {
    return buildMovableDeletableTile(
      key: spec.key,
      index: index,
      context: context,
      title: spec.name,
      icon: const Icon(Icons.article_outlined),
      subtitle: Row(
        children: [
          IconButton(
            tooltip: spec.visible ? 'Hide page' : 'Show page',
            icon: Icon(spec.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined),
            onPressed: () {
              if (!settings.setPageVisible(spec.key, !spec.visible)) {
                showSnackBar(ScaffoldMessenger.of(context), 'Keep at least one page visible');
              }
            },
          ),
          IconButton(
            tooltip: 'Use as startup page',
            icon: Icon(spec.startup ? Icons.star : Icons.star_outline),
            onPressed: () => settings.setStartupPage(spec.key),
          ),
          if (spec.startup) const Flexible(child: Text('Startup page')),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => EditPagePage(
            pageSpec: spec,
            onCreate: (updatedSpec) {
              settings.setPage(updatedSpec);
            },
          ),
        ),
      ),
      onDeleteTap: () => showDialog(
        context: context,
        builder: (context) => buildConfirmationDialog(
          context: context,
          title: 'Delete ${spec.name} page?',
          content: 'This action cannot be undone.',
          onPressed: () => settings.removePage(spec),
        ),
      ),
    );
  }

  Widget _buildAddPageTile(BuildContext context, PageSettings settings) {
    // Use a list tile to make this look consistent, but note its not
    // actually in the list like the others.
    return buildStaticTile(
      context: context,
      title: "Add new page",
      icon: const Icon(Icons.add_outlined),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => EditPagePage(
            onCreate: (spec) {
              settings.setPage(spec);
            },
          ),
        ),
      ),
    );
  }
}
