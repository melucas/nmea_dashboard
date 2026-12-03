// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:nmea_dashboard/state/device_services.dart';
import 'package:nmea_dashboard/state/settings/network.dart';

/// Bounded asynchronous raw-packet capture, independent of parser/display updates.
class NmeaCapture extends ChangeNotifier {
  final Future<Directory> Function() directory;
  final int maxBytes;
  final int maxPendingBytes;
  NmeaCapture({
    Future<Directory> Function()? directory,
    this.maxBytes = 50 * 1024 * 1024,
    this.maxPendingBytes = 2 * 1024 * 1024,
  }) : directory = directory ?? (() async => Directory(await DeviceServices.captureDirectory()));

  final _queue = Queue<List<int>>();
  final _clock = Stopwatch();
  RandomAccessFile? _output;
  Future<void>? _drainFuture;
  Future<void>? _stopFuture;
  Timer? _ticker;
  int _pendingBytes = 0;
  bool _starting = false;
  int _generation = 0;
  bool get starting => _starting;
  bool get busy => _starting || _stopFuture != null;
  bool _disposed = false;
  bool active = false;
  int bytes = 0;
  int packets = 0;
  String status = 'Not recording';
  File? lastFile;
  Duration get elapsed => _clock.elapsed;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> start(NetworkSettings settings) async {
    if (_disposed || active || _starting) {
      return;
    }
    _starting = true;
    final generation = ++_generation;
    try {
      await _stopFuture;
      final folder = await directory();
      if (_disposed || generation != _generation) {
        return;
      }
      await folder.create(recursive: true);
      final now = DateTime.now().toUtc();
      final file = File(
        '${folder.path}/NMEA_${now.toIso8601String().replaceAll(':', '-')}_${Random().nextInt(1 << 24).toRadixString(16)}.nmeacap',
      );
      final output = await file.open(mode: FileMode.writeOnly);
      if (_disposed || generation != _generation) {
        await output.close();
        await file.delete();
        return;
      }
      _output = output;
      lastFile = file;
      bytes = 0;
      packets = 0;
      _clock.reset();
      _clock.start();
      active = true;
      status = 'Recording';
      _enqueue({
        'format': 'nmea-dashboard-capture',
        'version': 1,
        'protocol': settings.protocol.name,
        'mode': settings.mode.name,
        'address': settings.ipAddress.address,
        'port': settings.port,
        'startedUtc': now.toIso8601String(),
      });
      if (active) {
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _notify());
      }
    } catch (error) {
      active = false;
      status = 'Cannot start capture: $error';
      await _output?.close();
      _output = null;
    } finally {
      _starting = false;
      _notify();
    }
  }

  /// Copies the original bytes before any message splitting or decoding occurs.
  void recordPacket(Uint8List packet) {
    if (!active || packet.isEmpty) {
      return;
    }
    if (_enqueue({
      'elapsedUs': _clock.elapsedMicroseconds,
      'receivedUtc': DateTime.now().toUtc().toIso8601String(),
      'data': base64Encode(packet),
    })) {
      packets++;
    }
  }

  void connectionOpened() {
    if (active) {
      _enqueue({'event': 'connectionOpened', 'elapsedUs': _clock.elapsedMicroseconds});
    }
  }

  bool _enqueue(Map<String, Object> record) {
    final encoded = utf8.encode('${jsonEncode(record)}\n');
    if (bytes + encoded.length > maxBytes || _pendingBytes + encoded.length > maxPendingBytes) {
      unawaited(
        stop(
          reason: bytes + encoded.length > maxBytes
              ? 'Stopped: 50 MB file limit reached'
              : 'Stopped: storage cannot keep up; final packet not recorded',
        ),
      );
      return false;
    }
    bytes += encoded.length;
    _pendingBytes += encoded.length;
    _queue.add(encoded);
    _drainFuture ??= _drain();
    return true;
  }

  Future<void> _drain() async {
    try {
      while (_queue.isNotEmpty) {
        final entry = _queue.removeFirst();
        await _output!.writeFrom(entry);
        _pendingBytes -= entry.length;
      }
    } catch (error) {
      active = false;
      status = 'Capture write failed: $error';
      _queue.clear();
      _pendingBytes = 0;
      // Schedule closing after this drain future has completed.
      scheduleMicrotask(() => unawaited(stop(reason: status)));
    } finally {
      _drainFuture = null;
    }
  }

  Future<void> stop({String reason = 'Stopped'}) {
    _generation++;
    if (_stopFuture != null) {
      return _stopFuture!;
    }
    active = false;
    _clock.stop();
    _ticker?.cancel();
    _ticker = null;
    status = reason;
    _notify();
    final operation = _close();
    _stopFuture = operation;
    return operation.whenComplete(() => _stopFuture = null);
  }

  Future<void> _close() async {
    final output = _output;
    try {
      await _drainFuture;
      await output?.flush();
    } catch (error) {
      status = 'Capture flush failed: $error';
    } finally {
      try {
        await output?.close();
      } catch (error) {
        status = 'Capture close failed: $error';
      }
      _output = null;
      _notify();
    }
  }

  Future<List<File>> recordings() async {
    final folder = await directory();
    if (!await folder.exists()) {
      return [];
    }
    final files = await folder
        .list()
        .where((entry) => entry is File && entry.path.endsWith('.nmeacap'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop(reason: 'Stopped: application closed'));
    super.dispose();
  }
}
