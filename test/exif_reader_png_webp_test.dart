import 'dart:typed_data';

import 'package:exif_kit/exif_kit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/container_builder.dart';
import 'support/jpeg_builder.dart';

void main() {
  final thumb = [0xFF, 0xD8, 0xFF, 0xDB, 1, 2, 3, 0xFF, 0xD9];

  for (final little in [true, false]) {
    final order = little ? 'II' : 'MM';
    final tiff = buildTiff(sampleIfd0(thumbnail: thumb), littleEndian: little);

    test('PNG eXIf chunk ($order)', () {
      final d = ExifReader.read(buildPng(tiff: tiff));
      expect(d.format, ExifImageFormat.png);
      expect(d.make, 'FUJIFILM');
      expect(d.orientation, ExifOrientation.rotate180);
      expect(d.latitude, closeTo(35.658666666, 1e-8));
      expect(d.hasThumbnail, isTrue);
      expect(ExifReader.thumbnail(buildPng(tiff: tiff)), thumb);
    });

    test('WebP EXIF chunk ($order)', () {
      final d = ExifReader.read(buildWebp(tiff: tiff));
      expect(d.format, ExifImageFormat.webp);
      expect(d.make, 'FUJIFILM');
      expect(d.orientation, ExifOrientation.rotate180);
      expect(d.latitude, closeTo(35.658666666, 1e-8));
      expect(ExifReader.thumbnail(buildWebp(tiff: tiff)), thumb);
    });
  }

  final tiff = buildTiff(sampleIfd0(), littleEndian: true);

  test('PNG eXIf after IDAT and with an Exif header is read', () {
    expect(ExifReader.read(buildPng(tiff: tiff, exifBeforeIdat: false)).make,
        'FUJIFILM');
    expect(ExifReader.read(buildPng(tiff: tiff, exifPrefix: true)).make,
        'FUJIFILM');
  });

  test('WebP EXIF chunk with an Exif header is read', () {
    expect(ExifReader.read(buildWebp(tiff: tiff, exifPrefix: true)).make,
        'FUJIFILM');
  });

  test('size from IHDR, VP8X, VP8 and VP8L when EXIF has none', () {
    final noSize =
        buildTiff(TiffIfd([TiffEntry.ascii(0x010F, 'X')]), littleEndian: true);
    final png =
        ExifReader.read(buildPng(tiff: noSize, width: 640, height: 480));
    expect((png.width, png.height), (640, 480));

    final vp8x =
        ExifReader.read(buildWebp(tiff: noSize, width: 300, height: 200));
    expect((vp8x.width, vp8x.height), (300, 200));

    final vp8 =
        ExifReader.read(buildWebp(extended: false, width: 1000, height: 750));
    expect((vp8.width, vp8.height), (1000, 750));

    final vp8l = ExifReader.read(buildWebp(
        extended: false, image: WebpImage.vp8l, width: 16383, height: 2));
    expect((vp8l.width, vp8l.height), (16383, 2));
  });

  test('files without EXIF give empty data in the right format', () {
    final png = ExifReader.read(buildPng());
    expect(png.format, ExifImageFormat.png);
    expect(png.make, isNull);
    expect(png.hasThumbnail, isFalse);
    expect(ExifReader.thumbnail(buildPng()), isNull);

    final webp = ExifReader.read(buildWebp(extended: false));
    expect(webp.format, ExifImageFormat.webp);
    expect(webp.make, isNull);
  });

  test('JPEG still goes through the JPEG reader', () {
    final d = ExifReader.read(buildJpeg(tiff: tiff));
    expect(d.format, ExifImageFormat.jpeg);
    expect(d.make, 'FUJIFILM');
  });

  test('other formats throw ExifUnsupportedFormatException', () {
    final gif = Uint8List.fromList('GIF89a'.codeUnits);
    expect(() => ExifReader.read(gif),
        throwsA(isA<ExifUnsupportedFormatException>()));
    expect(() => ExifReader.read(Uint8List(0)),
        throwsA(isA<ExifUnsupportedFormatException>()));
    final riffWave = Uint8List.fromList(
        [...'RIFF'.codeUnits, 4, 0, 0, 0, ...'WAVE'.codeUnits]);
    expect(() => ExifReader.read(riffWave),
        throwsA(isA<ExifUnsupportedFormatException>()));
  });

  test('truncated PNG and WebP do not crash', () {
    for (final full in [buildPng(tiff: tiff), buildWebp(tiff: tiff)]) {
      for (var cut = 0; cut < full.length; cut += 3) {
        try {
          ExifReader.read(Uint8List.sublistView(full, 0, cut));
        } on ExifKitException {
          // Typed errors are fine; anything else fails the test.
        }
      }
    }
  });
}
