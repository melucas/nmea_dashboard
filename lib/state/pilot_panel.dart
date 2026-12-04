// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/foundation.dart';

/// Session-only presentation state, independent of pilot commands and settings.
class PilotPanelState extends ChangeNotifier {
  bool _open = false;
  bool _docked = false;
  bool get isOpen => _open;
  bool get docked => _docked;

  void open() {
    _open = true;
    notifyListeners();
  }

  void close() {
    _open = false;
    _docked = false;
    notifyListeners();
  }

  void toggleDocked() {
    _docked = !_docked;
    notifyListeners();
  }
}
