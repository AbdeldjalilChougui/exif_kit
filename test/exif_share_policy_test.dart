import 'dart:io';

import 'package:exif_kit/exif_kit.dart';
import 'package:flutter_test/flutter_test.dart';

/// Tags of a phone photo with everything a share policy cares about.
Map<String, String> richTags() => {
      // From test/fixtures/pillow_ii.jpg (London, +01:00).
      ...ExifKit.readBytes(
              File('test/fixtures/pillow_ii.jpg').readAsBytesSync())
          .tags,
      'DateTimeDigitized': '2024:05:06 07:08:09',
      'SubSecTime': '1',
      'OffsetTime': '+01:00',
      'OffsetTimeDigitized': '+01:00',
      'GPSTimeStamp': '6/1,8/1,9/1',
      'GPSDateStamp': '2024:05:06',
      'GPSProcessingMethod': 'fused',
      'GPSSpeed': '3/1',
      'GPSImgDirection': '90/1',
      'GPSDestLatitude': '51/1,30/1,0/1',
      'BodySerialNumber': 'SN123',
      'LensSerialNumber': 'LSN9',
      'ImageUniqueID': 'abc123',
      'CameraOwnerName': 'Jane Doe',
      'Artist': 'Jane Doe',
      'ImageDescription': 'At home',
      'UserComment': 'with the kids',
      'Copyright': '(c) Jane',
      'LensModel': 'EF 50mm',
    };

ExifData data(Map<String, String> tags) => ExifData(tags: tags);

Map<String, Object?> plan(Map<String, String> tags, ExifSharePolicy policy) =>
    ExifChanges.forSharing(data(tags), policy).toMap();

List<String> removed(Map<String, Object?> map) =>
    (map['remove'] as List).cast<String>();

void main() {
  group('policy defaults', () {
    test('are privacy-first', () {
      const p = ExifSharePolicy();
      expect(p.location, ExifLocationPolicy.remove);
      expect(p.removeTimeZone, isTrue);
      expect(p.removeDeviceIds, isTrue);
      expect(p.removeOwner, isTrue);
      expect(p.stripAll, isFalse);
      // Kept because they do not identify where or who, and dropping them
      // breaks display (orientation) or attribution (copyright).
      expect(p.dates, ExifDatePolicy.keep);
      expect(p.keepCopyright, isTrue);
      expect(p.keepOrientation, isTrue);
      expect(ExifSharePolicy.standard, p);
      expect(p.keepsEverything, isFalse);
    });

    test('strict strips everything but orientation', () {
      expect(ExifSharePolicy.strict.stripAll, isTrue);
      expect(ExifSharePolicy.strict.keepCopyright, isFalse);
      expect(ExifSharePolicy.strict.keepOrientation, isTrue);
      expect(ExifSharePolicy.strict.location, ExifLocationPolicy.remove);
    });

    test('copyWith, equality and toString', () {
      final p = ExifSharePolicy.standard
          .copyWith(location: const ExifLocationPolicy.coarsen(1));
      expect(p.location.mode, ExifLocationMode.coarsen);
      expect(p.location.decimalPlaces, 1);
      expect(p, isNot(ExifSharePolicy.standard));
      expect(p.hashCode, p.copyWith().hashCode);
      expect(p.location.toString(), 'ExifLocationPolicy.coarsen(1)');
      expect(ExifLocationPolicy.keep.toString(), 'ExifLocationPolicy.keep');
    });

    test('coarsen decimal places are range-checked', () {
      // Non-const on purpose: a const call would fail at compile time.
      for (final n in [-1, 5]) {
        expect(() => ExifLocationPolicy.coarsen(n),
            throwsA(isA<AssertionError>()));
      }
      expect(() => ExifLocationPolicy.round(1, 1, 5), throwsArgumentError);
    });
  });

  group('location', () {
    test('standard removes every GPS tag and reports them', () {
      final tags = richTags();
      final changes = ExifChanges();
      final report =
          changes.applySharePolicy(data(tags), ExifSharePolicy.standard);
      final map = changes.toMap();
      expect(map['removeGps'], isTrue);
      expect(map['gps'], isNull);
      final gpsTags = tags.keys.where((k) => k.startsWith('GPS'));
      expect(gpsTags, hasLength(greaterThan(8)));
      expect(report.removed, containsAll(gpsTags));
      expect(report.touchedLocation, isTrue);
    });

    test('coarsen(2) rounds, keeps refs and drops the rest', () {
      final tags = richTags(); // 51.50343 N, 0.12767 W
      final changes = ExifChanges();
      final report = changes.applySharePolicy(
          data(tags),
          ExifSharePolicy.standard
              .copyWith(location: const ExifLocationPolicy.coarsen(2)));
      final map = changes.toMap();
      expect(map['gps'], {'latitude': 51.5, 'longitude': -0.13});
      // replaceGps: removes all GPS first (altitude, stamps, speed, ...).
      expect(map['removeGps'], isTrue);
      expect(report.changed, {
        'GPSLatitude': const ExifTagChange('51/1,30/1,617/50', '51.5'),
        'GPSLongitude': const ExifTagChange('0/1,7/1,198/5', '0.13'),
      });
      expect(
          report.removed,
          containsAll([
            'GPSAltitude',
            'GPSAltitudeRef',
            'GPSTimeStamp',
            'GPSDateStamp',
            'GPSProcessingMethod',
            'GPSSpeed',
            'GPSImgDirection',
            'GPSDestLatitude',
          ]));
      expect(report.removed, isNot(contains('GPSLatitudeRef')));
      expect(report.removed, isNot(contains('GPSLongitudeRef')));
    });

    test('coarsen(1) in the southern and eastern hemispheres', () {
      final tags = ExifKit.readBytes(
              File('test/fixtures/pillow_mm.jpg').readAsBytesSync())
          .tags; // 33.88 S, 151.21 E
      final map = plan(
          tags,
          ExifSharePolicy.standard
              .copyWith(location: const ExifLocationPolicy.coarsen(1)));
      expect(map['gps'], {'latitude': -33.9, 'longitude': 151.2});
    });

    test('coarsen with no GPS, or only redacted zeros, just removes', () {
      const p = ExifSharePolicy(location: ExifLocationPolicy.coarsen(2));
      expect(plan({'Make': 'X'}, p)['gps'], isNull);
      expect(plan({'Make': 'X'}, p)['removeGps'], isTrue);
      final redacted = {
        'GPSLatitude': '0/1,0/1,0/1',
        'GPSLongitude': '0/1,0/1,0/1',
      };
      final changes = ExifChanges();
      final report = changes.applySharePolicy(data(redacted), p);
      expect(changes.toMap()['gps'], isNull);
      expect(report.removed, ['GPSLatitude', 'GPSLongitude']);
    });

    test('keep leaves GPS alone (except UTC stamps when removing the zone)',
        () {
      final map = plan(
          richTags(), const ExifSharePolicy(location: ExifLocationPolicy.keep));
      expect(map['removeGps'], isFalse);
      expect(map['gps'], isNull);
      expect(removed(map), containsAll(['GPSTimeStamp', 'GPSDateStamp']));
      expect(removed(map), isNot(contains('GPSLatitude')));
    });

    test('rounding is symmetric across hemispheres', () {
      expect(ExifLocationPolicy.round(-0.5, 0.5, 0),
          (latitude: -1.0, longitude: 1.0));
      expect(ExifLocationPolicy.round(36.7538, -3.0588, 2),
          (latitude: 36.75, longitude: -3.06));
      expect(ExifLocationPolicy.round(-36.7538, 3.0588, 1),
          (latitude: -36.8, longitude: 3.1));
    });

    test('Equator: a fix just south rounds to +0, not -0', () {
      final r = ExifLocationPolicy.round(-0.004, -0.001, 2);
      expect(r.latitude, 0.0);
      expect(r.latitude.isNegative, isFalse);
      expect(r.longitude.isNegative, isFalse);
      // So the written reference is N/E, not a stray S/W.
      final report = ExifChanges().applySharePolicy(
          data({
            'GPSLatitude': '0/1,0/1,144/10',
            'GPSLatitudeRef': 'S',
            'GPSLongitude': '0/1,0/1,36/10',
            'GPSLongitudeRef': 'W',
          }),
          const ExifSharePolicy(location: ExifLocationPolicy.coarsen(2)));
      expect(report.changed['GPSLatitudeRef'], const ExifTagChange('S', 'N'));
      expect(report.changed['GPSLongitudeRef'], const ExifTagChange('W', 'E'));
    });

    test('antimeridian: -180 and 180 both come out as 180', () {
      expect(ExifLocationPolicy.round(10, -179.996, 2).longitude, 180.0);
      expect(ExifLocationPolicy.round(10, 179.996, 2).longitude, 180.0);
      expect(ExifLocationPolicy.round(10, -180, 0).longitude, 180.0);
      expect(ExifLocationPolicy.round(10, -179.994, 2).longitude, -179.99);
    });

    test('poles stay in range', () {
      expect(ExifLocationPolicy.round(89.996, 0, 2).latitude, 90.0);
      expect(ExifLocationPolicy.round(-89.996, 0, 2).latitude, -90.0);
      expect(ExifLocationPolicy.round(89.96, 0, 0).latitude, 90.0);
    });
  });

  group('time zone and dates', () {
    test('removeTimeZone removes the three offsets and GPS UTC stamps', () {
      final map = plan(
          richTags(),
          const ExifSharePolicy(
              location: ExifLocationPolicy.keep,
              removeDeviceIds: false,
              removeOwner: false));
      expect(
          removed(map),
          containsAll([
            'OffsetTime',
            'OffsetTimeOriginal',
            'OffsetTimeDigitized',
            'GPSTimeStamp',
            'GPSDateStamp',
          ]));
      expect(map['set'], isEmpty);
    });

    test('removeTimeZone: false keeps the offsets', () {
      final map = plan(
          richTags(),
          const ExifSharePolicy(
              location: ExifLocationPolicy.keep, removeTimeZone: false));
      expect(removed(map), isNot(contains('OffsetTimeOriginal')));
      expect(removed(map), isNot(contains('GPSTimeStamp')));
    });

    test('dateOnly keeps the day, zeroes the time, drops sub-seconds', () {
      final tags = richTags()..['DateTimeDigitized'] = '    :  :     :  :  ';
      final changes = ExifChanges();
      final report = changes.applySharePolicy(
          data(tags),
          const ExifSharePolicy(
              location: ExifLocationPolicy.keep,
              removeTimeZone: false,
              dates: ExifDatePolicy.dateOnly));
      expect(changes.toMap()['set'], {
        'DateTime': '2024:05:06 00:00:00',
        'DateTimeOriginal': '2024:05:06 00:00:00',
      });
      expect(report.changed['DateTimeOriginal'],
          const ExifTagChange('2024:05:06 07:08:09', '2024:05:06 00:00:00'));
      // An unparseable date cannot be normalised, so it goes.
      expect(
          report.removed,
          containsAll([
            'DateTimeDigitized',
            'SubSecTime',
            'SubSecTimeOriginal',
            'GPSTimeStamp',
          ]));
      expect(report.removed, isNot(contains('GPSDateStamp')));
      expect(report.removed, isNot(contains('OffsetTimeOriginal')));
    });

    test('dates: remove drops every date, offset and GPS stamp', () {
      final report = ExifChanges().applySharePolicy(
          data(richTags()),
          const ExifSharePolicy(
              location: ExifLocationPolicy.keep,
              removeTimeZone: false,
              dates: ExifDatePolicy.remove));
      expect(
          report.removed,
          containsAll([
            'DateTime',
            'DateTimeOriginal',
            'DateTimeDigitized',
            'SubSecTime',
            'SubSecTimeOriginal',
            'OffsetTime',
            'OffsetTimeOriginal',
            'OffsetTimeDigitized',
            'GPSTimeStamp',
            'GPSDateStamp',
          ]));
      expect(report.removed, isNot(contains('GPSLatitude')));
    });
  });

  group('device ids, owner, copyright, orientation', () {
    test('standard removes ids and owner text, keeps camera and copyright', () {
      final changes = ExifChanges();
      final report =
          changes.applySharePolicy(data(richTags()), ExifSharePolicy.standard);
      expect(
          report.removed,
          containsAll([
            'BodySerialNumber',
            'LensSerialNumber',
            'ImageUniqueID',
            'CameraOwnerName',
            'Artist',
            'ImageDescription',
            'UserComment',
          ]));
      for (final kept in [
        'Make',
        'Model',
        'LensModel',
        'Copyright',
        'Orientation',
        'DateTimeOriginal',
        'FNumber',
        'ImageWidth',
      ]) {
        expect(report.removed, isNot(contains(kept)), reason: kept);
      }
      expect(report.changed, isEmpty);
      // Opaque blocks that may hold copies of any of it go too, even though
      // the reader does not return them.
      expect(removed(changes.toMap()), containsAll(['MakerNote', 'Xmp']));
    });

    test('each group can be kept', () {
      final map = plan(richTags(),
          const ExifSharePolicy(removeDeviceIds: false, removeOwner: false));
      expect(removed(map), isNot(contains('BodySerialNumber')));
      expect(removed(map), isNot(contains('Artist')));
      expect(removed(map), contains('MakerNote'));
    });

    test('keepCopyright: false and keepOrientation: false', () {
      final report = ExifChanges().applySharePolicy(data(richTags()),
          const ExifSharePolicy(keepCopyright: false, keepOrientation: false));
      expect(report.removed, containsAll(['Copyright', 'Orientation']));
    });

    test('a keep-everything policy is a no-op', () {
      const p = ExifSharePolicy(
        location: ExifLocationPolicy.keep,
        removeTimeZone: false,
        removeDeviceIds: false,
        removeOwner: false,
      );
      expect(p.keepsEverything, isTrue);
      final changes = ExifChanges();
      final report = changes.applySharePolicy(data(richTags()), p);
      expect(changes.isEmpty, isTrue);
      expect(report.isEmpty, isTrue);
    });
  });

  group('strict', () {
    test('strips all but orientation and structural tags', () {
      final changes = ExifChanges();
      final report =
          changes.applySharePolicy(data(richTags()), ExifSharePolicy.strict);
      final map = changes.toMap();
      expect(map['strip'], isTrue);
      expect(map['keepOrientation'], isTrue);
      expect(map['set'], isEmpty);
      final left = richTags().keys.toSet()..removeAll(report.removed);
      expect(left, {'Orientation', 'ImageWidth', 'ImageLength'});
    });

    test('stripAll still honours coarsening and keepCopyright', () {
      final changes = ExifChanges();
      final report = changes.applySharePolicy(
          data(richTags()),
          const ExifSharePolicy(
              stripAll: true, location: ExifLocationPolicy.coarsen(1)));
      final map = changes.toMap();
      expect(map['strip'], isTrue);
      expect(map['gps'], {'latitude': 51.5, 'longitude': -0.1});
      expect(map['set'], {'Copyright': '(c) Jane'});
      expect(report.removed, isNot(contains('Copyright')));
      expect(report.removed, contains('Make'));
      expect(report.changed.keys, ['GPSLatitude', 'GPSLongitude']);
    });
  });

  group('report', () {
    test('compare lists removed, changed and added tags, sorted', () {
      final r = ExifShareReport.compare(
        {'b': '1', 'a': '1', 'c': '1', 'GPSAltitude': '1'},
        {'c': '2', 'd': '1'},
      );
      expect(r.removed, ['GPSAltitude', 'a', 'b']);
      expect(r.changed, {
        'c': const ExifTagChange('1', '2'),
        'd': const ExifTagChange(null, '1'),
      });
      expect(r.changed.keys, ['c', 'd']);
      expect(r.isEmpty, isFalse);
      expect(r.touchedLocation, isTrue);
      expect(ExifShareReport.compare({'a': '1'}, {'a': '1'}).isEmpty, isTrue);
    });

    test('is immutable', () {
      final r = ExifShareReport.compare({'a': '1'}, {});
      expect(() => r.removed.add('x'), throwsUnsupportedError);
      expect(() => r.changed['x'] = const ExifTagChange(null, 'y'),
          throwsUnsupportedError);
    });
  });

  test('replaceGps removes all GPS, then writes the position', () {
    final map = (ExifChanges()..replaceGps(latitude: 1, longitude: 2)).toMap();
    expect(map['removeGps'], isTrue);
    expect(map['gps'], {'latitude': 1.0, 'longitude': 2.0});
    // setGps alone still only overwrites the position.
    expect(
        (ExifChanges()..setGps(latitude: 1, longitude: 2)).toMap()['removeGps'],
        isFalse);
  });
}
