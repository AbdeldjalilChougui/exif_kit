import 'dart:io';

import 'package:exif_kit/exif_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fakes the Android side: `read` parses the real file with the pure-Dart
/// reader, `write` records the changes and the next `read` of that path
/// returns the tags the changes would leave (modelled by the report).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  final written = <String, Map<String, String>>{};
  Object? Function(MethodCall call)? failWrite;
  late Directory dir;
  late String source;
  late List<int> original;

  Map<String, String> fileTags(String path) =>
      ExifKit.readBytes(File(path).readAsBytesSync()).tags;

  setUp(() async {
    calls.clear();
    written.clear();
    failWrite = null;
    dir = await Directory.systemTemp.createTemp('exif_kit_share');
    source = '${dir.path}/original.jpg';
    await File('test/fixtures/pillow_ii.jpg').copy(source);
    original = File(source).readAsBytesSync();
    messenger.setMockMethodCallHandler(ExifKit.channel, (call) async {
      calls.add(call);
      final args = call.arguments as Map;
      switch (call.method) {
        case 'read':
          final path = args['source'] as String;
          return {
            'tags': written[path] ?? fileTags(path),
            'format': 'jpeg',
          };
        case 'write':
          if (failWrite != null) return failWrite!(call);
          final path = args['path'] as String;
          final before = ExifData(tags: fileTags(path));
          // Rebuild the same changes to model the device result.
          final report = ExifChanges().applySharePolicy(
              before, _lastPolicy ?? ExifSharePolicy.standard);
          written[path] = {
            for (final e in before.tags.entries)
              if (!report.removed.contains(e.key)) e.key: e.value,
            for (final e in report.changed.entries) e.key: e.value.after,
          };
          return null;
      }
      return null;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(ExifKit.channel, null);
    debugDefaultTargetPlatformOverride = null;
    _lastPolicy = null;
    await dir.delete(recursive: true);
  });

  Future<ExifShareReport> share(String dest,
      [ExifSharePolicy policy = ExifSharePolicy.standard]) {
    _lastPolicy = policy;
    return ExifKit.prepareForSharing(source, dest, policy: policy);
  }

  void expectOriginalUntouched() =>
      expect(File(source).readAsBytesSync(), original);

  test('copies, edits only the copy, and reports what changed', () async {
    final dest = '${dir.path}/share.jpg';
    final report = await share(dest);

    expect(calls.map((c) => c.method), ['read', 'write', 'read']);
    for (final c in calls) {
      final args = c.arguments as Map;
      expect(args['source'] ?? args['path'], dest,
          reason: 'the original must never reach the platform');
    }
    final changes = (calls[1].arguments as Map)['changes'] as Map;
    expect(changes['removeGps'], isTrue);
    expect(changes['remove'], contains('OffsetTimeOriginal'));

    expect(report.removed, [
      'GPSAltitude',
      'GPSAltitudeRef',
      'GPSLatitude',
      'GPSLatitudeRef',
      'GPSLongitude',
      'GPSLongitudeRef',
      'OffsetTimeOriginal',
    ]);
    expect(report.changed, isEmpty);
    expect(File(dest).existsSync(), isTrue);
    expectOriginalUntouched();
  });

  test('coarsening is reported as a change', () async {
    final report = await share('${dir.path}/c.jpg',
        const ExifSharePolicy(location: ExifLocationPolicy.coarsen(1)));
    final changes = (calls[1].arguments as Map)['changes'] as Map;
    expect(changes['gps'], {'latitude': 51.5, 'longitude': -0.1});
    expect(report.changed.keys, ['GPSLatitude', 'GPSLongitude']);
    expect(report.removed, contains('GPSAltitude'));
    expectOriginalUntouched();
  });

  test('source == destination is refused before anything happens', () async {
    for (final dest in [
      source,
      '${dir.path}/./original.jpg',
      '${dir.path}/sub/../original.jpg',
    ]) {
      await expectLater(
          share(dest), throwsA(isA<ExifInvalidArgumentException>()),
          reason: dest);
    }
    expect(calls, isEmpty);
    expectOriginalUntouched();
  });

  test('a destination linking to the source is refused', () async {
    final link = Link('${dir.path}/link.jpg')..createSync(source);
    await expectLater(
        share(link.path), throwsA(isA<ExifInvalidArgumentException>()));
    expect(calls, isEmpty);
    expectOriginalUntouched();
  });

  test('bad arguments map to the package exceptions', () async {
    await expectLater(ExifKit.prepareForSharing('', '/a.jpg'),
        throwsA(isA<ExifInvalidArgumentException>()));
    await expectLater(ExifKit.prepareForSharing(source, ''),
        throwsA(isA<ExifInvalidArgumentException>()));
    await expectLater(
        ExifKit.prepareForSharing('content://media/1', '${dir.path}/x.jpg'),
        throwsA(isA<ExifInvalidArgumentException>()));
    await expectLater(ExifKit.prepareForSharing(source, 'content://media/1'),
        throwsA(isA<ExifWriteNotAllowedException>()));
    await expectLater(ExifKit.prepareForSharing(source, 'relative.jpg'),
        throwsA(isA<ExifInvalidArgumentException>()));
    await expectLater(
        ExifKit.prepareForSharing(
            '${dir.path}/missing.jpg', '${dir.path}/o.jpg'),
        throwsA(isA<ExifFileNotFoundException>()));
    expect(calls, isEmpty);
  });

  test('a failed write deletes the copy and keeps the original', () async {
    final dest = '${dir.path}/fail.jpg';
    failWrite = (_) =>
        throw PlatformException(code: 'PERMISSION_DENIED', message: 'EACCES');
    await expectLater(
        share(dest), throwsA(isA<ExifWriteNotAllowedException>()));
    expect(File(dest).existsSync(), isFalse,
        reason: 'an unredacted copy must not be left behind');
    expectOriginalUntouched();
  });

  test('off Android nothing is copied', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final dest = '${dir.path}/linux.jpg';
    await expectLater(
        share(dest), throwsA(isA<ExifUnsupportedPlatformException>()));
    expect(File(dest).existsSync(), isFalse);
    expect(calls, isEmpty);
  });
}

ExifSharePolicy? _lastPolicy;
