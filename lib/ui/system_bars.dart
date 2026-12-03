// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';

/// Native insets controls work with Android's enforced edge-to-edge layout.
class SystemBars extends StatefulWidget {
  final UiSettings settings;
  final Widget child;
  const SystemBars({required this.settings, required this.child, super.key});
  @override
  State<SystemBars> createState() => _SystemBarsState();
}

class _SystemBarsState extends State<SystemBars> with WidgetsBindingObserver {
  static final _log = Logger('SystemBars');
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_apply);
    _apply();
  }

  @override
  void didUpdateWidget(SystemBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      oldWidget.settings.removeListener(_apply);
      widget.settings.addListener(_apply);
      _apply();
    }
  }

  Future<void> _apply() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    try {
      await DeviceServices.setBars(
        status: widget.settings.showStatusBar,
        navigation: widget.settings.showNavigationBar,
      );
    } catch (error) {
      _log.warning('Cannot apply system bar settings: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _apply();
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_apply);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
