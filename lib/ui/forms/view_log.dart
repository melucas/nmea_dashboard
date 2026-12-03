// Copyright Jody M Sankey 2023
// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/nmea_capture.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:logging/logging.dart';
import 'package:nmea_dashboard/state/log_set.dart';
import 'package:nmea_dashboard/ui/forms/abstract.dart';
import 'package:provider/provider.dart';

const double _cellPadding = 4.0;

final Map<Level, Color> _levelColors = {
  Level.FINE: Colors.blue.shade300,
  Level.INFO: Colors.green.shade300,
  Level.WARNING: Colors.yellow,
  Level.SEVERE: Colors.red.shade400,
  Level.SHOUT: Colors.pink.shade300,
};

/// A form that lets the user view and copy the log in real time.
class ViewLogPage extends StatelessFormPage {
  ViewLogPage({super.key})
    : super(
        title: 'Debug Log',
        actions: [_CopyButton(), _ClearButton(), const HelpButton('view_log.md')],
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        content: _ViewLogContent(),
      );
}

class _ClearButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final logSet = Provider.of<LogSet>(context);
    final sm = ScaffoldMessenger.of(context);
    return IconButton(
      icon: const Icon(Icons.settings_backup_restore_outlined),
      onPressed: () {
        logSet.clear();
        showSnackBar(sm, 'Cleared all log entries');
      },
    );
  }
}

class _CopyButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final logSet = Provider.of<LogSet>(context);
    return IconButton(
      icon: const Icon(Icons.copy_all_outlined),
      onPressed: () => _copyLogToClipboard(context, logSet),
    );
  }
}

void _copyLogToClipboard(BuildContext context, LogSet logSet) {
  final sm = ScaffoldMessenger.of(context);
  Clipboard.setData(
    ClipboardData(text: logSet.toString()),
  ).then((_) => showSnackBar(sm, 'Log copied to clipboard'));
}

class _CaptureControls extends StatefulWidget {
  @override
  State<_CaptureControls> createState() => _CaptureControlsState();
}

class _CaptureControlsState extends State<_CaptureControls> {
  bool _busy = false;
  Future<void> _record(bool enabled) async {
    setState(() {
      _busy = true;
    });
    final capture = context.read<NmeaCapture>();
    if (enabled) {
      await capture.start(context.read<NetworkSettings>());
    } else {
      await capture.stop();
    }
    if (mounted) {
      setState(() {
        _busy = false;
      });
    }
  }

  Future<void> _export() async {
    setState(() {
      _busy = true;
    });
    try {
      final capture = context.read<NmeaCapture>();
      await capture.stop(reason: capture.status);
      final files = await capture.recordings();
      if (!mounted) {
        return;
      }
      if (files.isEmpty) {
        showSnackBar(ScaffoldMessenger.of(context), 'No recordings yet');
        return;
      }
      final selected = await showDialog<int>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Export recording'),
          children: [
            for (int i = 0; i < files.length; i++)
              ListTile(
                title: Text(files[i].uri.pathSegments.last),
                onTap: () => Navigator.pop(context, i),
                trailing: IconButton(
                  tooltip: 'Delete recording',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Delete recording?'),
                        content: const Text('Export a copy first if you want to keep it.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed == true && context.mounted) {
                      try {
                        await files[i].delete();
                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                      } catch (error) {
                        if (context.mounted) {
                          showSnackBar(
                            ScaffoldMessenger.of(context),
                            'Cannot delete recording: $error',
                          );
                        }
                      }
                    }
                  },
                ),
              ),
          ],
        ),
      );
      if (selected != null) {
        final file = files[selected];
        final saved = await DeviceServices.exportCapture(file.path, file.uri.pathSegments.last);
        if (saved && mounted) {
          showSnackBar(ScaffoldMessenger.of(context), 'Recording exported');
        }
      }
    } catch (error) {
      if (mounted) {
        showSnackBar(ScaffoldMessenger.of(context), 'Cannot export recording: $error');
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
  Widget build(BuildContext context) {
    final capture = context.watch<NmeaCapture>();
    final seconds = capture.elapsed.inSeconds;
    return Material(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            title: const Text('Capture NMEA data'),
            value: capture.active,
            onChanged: _busy || capture.busy ? null : _record,
            subtitle: Text(
              '${capture.status} · ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')} '
              '· ${(capture.bytes / 1024).toStringAsFixed(1)} KB · ${capture.packets} packets',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.save_alt),
                label: const Text('Export recording'),
                onPressed: capture.active || capture.busy || _busy ? null : _export,
              ),
            ],
          ),
          const Text(
            '50 MB per file. Export saves a copy; delete old recordings here to free space. '
            'Raw traffic may include your location.',
          ),
          const Divider(),
        ],
      ),
    );
  }
}

class _ViewLogContent extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final logSet = Provider.of<LogSet>(context);
    return Form(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (context.watch<DataSet?>() != null)
            ChangeNotifierProvider<NmeaCapture>.value(
              value: context.read<DataSet>().capture,
              child: _CaptureControls(),
            ),
          // Delegate contruction of the log listing.
          Expanded(child: _buildLogMessages(context, logSet)),
          // Gap to stop the log crowding the buttons.
          const SizedBox(height: 15),
          // Buttons that we want all users to be able to find even if they
          // might not understand toolbars.
          Row(
            children: [
              Expanded(
                child: buildOtherButton(
                  context: context,
                  onPressed: () => _copyLogToClipboard(context, logSet),
                  text: 'COPY',
                ),
              ),
              const SizedBox(width: 20.0),
              Expanded(child: buildCloseButton(context)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLogMessages(BuildContext context, LogSet logSet) {
    final entries = logSet.entries;
    return ListView.builder(
      itemCount: entries.length,
      // Reversing the contents and listview gives better scroll behavior favoring the end.
      reverse: true,
      itemBuilder: (context, index) => _buildLogMessage(entries[entries.length - 1 - index]),
    );
  }

  Widget _buildLogMessage(LogEntry entry) {
    return DefaultTextStyle.merge(
      style: TextStyle(color: _levelColors[entry.level] ?? Colors.white),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(_cellPadding),
            child: Text(DateFormat('Hms').format(entry.time)),
          ),
          Container(
            constraints: const BoxConstraints.tightFor(width: 20),
            padding: const EdgeInsets.all(_cellPadding),
            child: Center(child: Text(entry.level.toString()[0])),
          ),
          Flexible(
            child: Padding(padding: const EdgeInsets.all(_cellPadding), child: Text(entry.message)),
          ),
        ],
      ),
    );
  }
}
