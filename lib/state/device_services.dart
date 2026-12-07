// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'package:flutter/services.dart';

/// Small Android integration; no storage permissions or shared-directory assumptions.
class DeviceServices {
  static const channel = MethodChannel('com.jsankey.nmea_dashboard/device');

  static Future<void> setBars({required bool status, required bool navigation}) async {
    await channel.invokeMethod<void>('setBars', {'status': status, 'navigation': navigation});
  }

  static Future<String> captureDirectory() async {
    final path = await channel.invokeMethod<String>('captureDirectory');
    if (path == null) {
      throw StateError('Capture storage is unavailable');
    }
    return path;
  }

  static Future<String?> openPages() => channel.invokeMethod<String>('openPages');

  // Reuse the bounded Android JSON document picker for both configuration and legacy pages.
  static Future<String?> openConfiguration() => openPages();

  static Future<bool> saveText(String name, String text) async =>
      await channel.invokeMethod<bool>('saveDocument', {
        'name': name,
        'mime': 'application/json',
        'text': text,
      }) ??
      false;

  static Future<bool> exportCapture(String path, String name) async =>
      await channel.invokeMethod<bool>('saveDocument', {
        'name': name,
        'mime': 'application/octet-stream',
        'path': path,
      }) ??
      false;
}
