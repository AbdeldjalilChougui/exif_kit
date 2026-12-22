import 'dart:convert';
import 'dart:typed_data';

/// Test-only PNG and WebP writers that wrap a TIFF/EXIF block from
/// `buildTiff`, independent of the reader under test.

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

List<int> _be32(int v) =>
    [v >> 24 & 0xFF, v >> 16 & 0xFF, v >> 8 & 0xFF, v & 0xFF];

List<int> _le32(int v) =>
    [v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF, v >> 24 & 0xFF];

List<int> _le24(int v) => [v & 0xFF, v >> 8 & 0xFF, v >> 16 & 0xFF];

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final b in data) {
    crc ^= b;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

List<int> _pngChunk(String type, List<int> data) {
  final typeAndData = [...ascii.encode(type), ...data];
  return [..._be32(data.length), ...typeAndData, ..._be32(_crc32(typeAndData))];
}

/// A PNG with an `IHDR` of [width] x [height] and, when [tiff] is given, an
/// `eXIf` chunk holding it. [exifBeforeIdat] places `eXIf` before or after
/// the image data (both are allowed). [exifPrefix] prepends `Exif\0\0`, as
/// some writers do.
Uint8List buildPng({
  Uint8List? tiff,
  int width = 4,
  int height = 3,
  bool exifBeforeIdat = true,
  bool exifPrefix = false,
}) {
  final ihdr = [..._be32(width), ..._be32(height), 8, 2, 0, 0, 0];
  final exif = tiff == null
      ? <int>[]
      : _pngChunk('eXIf', [
          if (exifPrefix) ...[0x45, 0x78, 0x69, 0x66, 0, 0],
          ...tiff,
        ]);
  final idat = _pngChunk('IDAT', [0x78, 0x9C, 0x63, 0, 0, 0, 1, 0, 1]);
  return Uint8List.fromList([
    ..._pngSignature,
    ..._pngChunk('IHDR', ihdr),
    if (exifBeforeIdat) ...exif,
    ...idat,
    if (!exifBeforeIdat) ...exif,
    ..._pngChunk('IEND', []),
  ]);
}

List<int> _riffChunk(String fourcc, List<int> data) => [
      ...ascii.encode(fourcc),
      ..._le32(data.length),
      ...data,
      if (data.length.isOdd) 0
    ];

/// Image chunk kinds for [buildWebp].
enum WebpImage { vp8, vp8l }

/// An extended WebP (`VP8X`) with a canvas of [width] x [height], an image
/// chunk of kind [image] and, when [tiff] is given, an `EXIF` chunk.
/// With [extended] false it is a simple WebP: only the image chunk.
Uint8List buildWebp({
  Uint8List? tiff,
  int width = 5,
  int height = 7,
  WebpImage image = WebpImage.vp8,
  bool extended = true,
  bool exifPrefix = false,
}) {
  final List<int> imageChunk;
  if (image == WebpImage.vp8) {
    // Frame tag (3 bytes), start code, then 14-bit width and height.
    imageChunk = _riffChunk('VP8 ', [
      0x10, 0x02, 0x00, 0x9D, 0x01, 0x2A, //
      width & 0xFF, width >> 8 & 0x3F, height & 0xFF, height >> 8 & 0x3F,
      0, 0,
    ]);
  } else {
    // Signature 0x2F, then (width - 1) and (height - 1) as 14-bit fields.
    final bits = (width - 1) | (height - 1) << 14;
    imageChunk = _riffChunk('VP8L', [0x2F, ..._le32(bits), 0]);
  }
  final body = <int>[
    if (extended)
      ..._riffChunk('VP8X', [
        tiff == null ? 0 : 0x08, 0, 0, 0, // flags: EXIF present
        ..._le24(width - 1), ..._le24(height - 1),
      ]),
    ...imageChunk,
    if (tiff != null)
      ..._riffChunk('EXIF', [
        if (exifPrefix) ...[0x45, 0x78, 0x69, 0x66, 0, 0],
        ...tiff,
      ]),
  ];
  return Uint8List.fromList([
    ...ascii.encode('RIFF'),
    ..._le32(4 + body.length),
    ...ascii.encode('WEBP'),
    ...body,
  ]);
}
