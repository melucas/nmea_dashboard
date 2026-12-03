import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:nmea_dashboard/state/nmea_capture.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late NetworkSettings settings;
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('nmea-capture-test-');
    SharedPreferences.setMockInitialValues({});
    settings = NetworkSettings(await SharedPreferences.getInstance());
    settings.set(protocol: NetworkProtocol.nmea2000raw, port: 2001);
  });
  tearDown(() async {
    await folder.delete(recursive: true);
  });

  test('capture preserves packet boundaries and bytes before parsing; stop flushes', () async {
    final capture = NmeaCapture(directory: () async => folder);
    expect(capture.active, isFalse);
    await capture.start(settings);
    final packets = [
      Uint8List.fromList([0, 255, 13, 10]),
      Uint8List.fromList('partial RAW'.codeUnits),
    ];
    capture.connectionOpened();
    for (final packet in packets) {
      capture.recordPacket(packet);
    }
    await capture.stop();
    final lines = await capture.lastFile!.readAsLines();
    final records = lines.map((line) => jsonDecode(line) as Map<String, dynamic>).toList();
    expect(records.first['protocol'], 'nmea2000raw');
    expect(records.first['port'], 2001);
    final data = records.where((record) => record.containsKey('data')).toList();
    expect(data.length, 2);
    for (int i = 0; i < data.length; i++) {
      expect(base64Decode(data[i]['data']), packets[i]);
    }
    expect(data[1]['elapsedUs'], greaterThanOrEqualTo(data[0]['elapsedUs']));
    capture.recordPacket(Uint8List.fromList([1]));
    expect(capture.packets, 2);
    expect(capture.active, isFalse);
    capture.dispose();
  });

  test('file and queue limits stop recording without throwing into reception', () async {
    for (final pending in [1024 * 1024, 32]) {
      final capture = NmeaCapture(
        directory: () async => folder,
        maxBytes: 600,
        maxPendingBytes: pending,
      );
      await capture.start(settings);
      capture.recordPacket(Uint8List(1000));
      await capture.stop();
      expect(capture.active, isFalse);
      expect(capture.bytes, lessThanOrEqualTo(600));
      expect(capture.status, contains('Stopped'));
      capture.dispose();
    }
  });

  test('new sessions keep older captures and never resume automatically', () async {
    final capture = NmeaCapture(directory: () async => folder);
    await capture.start(settings);
    capture.recordPacket(Uint8List.fromList([1]));
    await capture.stop();
    final first = capture.lastFile!.path;
    settings.set(protocol: NetworkProtocol.nmea0183, port: 2002);
    await capture.start(settings);
    capture.recordPacket(Uint8List.fromList([2]));
    await capture.stop();
    expect(capture.lastFile!.path, isNot(first));
    final restarted = NmeaCapture(directory: () async => folder);
    expect(restarted.active, isFalse);
    expect((await restarted.recordings()).length, 2);
    capture.dispose();
    restarted.dispose();
  });

  test('stopping while storage is opening cancels the pending session safely', () async {
    final ready = Completer<Directory>();
    final capture = NmeaCapture(directory: () => ready.future);
    final starting = capture.start(settings);
    await capture.stop();
    ready.complete(folder);
    await starting;
    expect(capture.active, isFalse);
    expect(await folder.list().toList(), isEmpty);
    capture.dispose();
  });

  test('storage-open failure is visible and does not enable recording', () async {
    final capture = NmeaCapture(
      directory: () async => throw const FileSystemException('Storage full'),
    );
    await capture.start(settings);
    expect(capture.active, isFalse);
    expect(capture.status, contains('Storage full'));
    capture.recordPacket(Uint8List(8));
    await capture.stop(reason: capture.status);
    capture.dispose();
  });
}
