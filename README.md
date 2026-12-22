# exif_kit

Read and write EXIF metadata (GPS, orientation, capture date with time-zone offset, camera
settings) through androidx ExifInterface, with a pure-Dart JPEG, PNG and WebP reader as a
fallback.

[![pub package](https://img.shields.io/pub/v/exif_kit.svg)](https://pub.dev/packages/exif_kit)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

**Android only; iOS not supported.** Native read/write on Android; pure-Dart read fallback
elsewhere (JPEG, PNG and WebP files, no writing).

## Features

- `ExifKit.read(pathOrUri)` returns `ExifData` with typed getters: `make`, `model`, `software`,
  `orientation`, `rotationDegrees`, `dateTimeOriginal`, `offsetTimeOriginal`,
  `dateTimeOriginalUtc`, `latitude`, `longitude`, `altitude`, `exposureTime`, `fNumber`, `iso`,
  `focalLength`, `focalLengthIn35mmFilm`, `lensMake`, `lensModel`, `width`, `height`, plus the
  raw `tags` map.
- Reads file paths and `content://` URIs (via `ContentResolver.openFileDescriptor`), including
  `MediaStore.setRequireOriginal` for unredacted GPS on Android 10+.
- Formats: whatever androidx ExifInterface 1.4 reads (JPEG, PNG, WebP, HEIF/HEIC/AVIF, DNG and
  several camera raw formats). Writing: JPEG, PNG and WebP.
- `ExifKit.write(path, ExifChanges)` for batch edits, and one-call helpers `setGps`, `removeGps`,
  `setOrientation`, `setDateTimeOriginal` and a `strip({keepOrientation})` privacy helper.
- `ExifKit.prepareForSharing(source, destination, policy: ...)`: a cleaned copy for sharing,
  with location removed or coarsened, time-zone offset, serials and owner text removed, and a
  report of what changed. The original is never touched.
- `ExifKit.thumbnail(source)` and `ExifKit.rotationDegrees(source)`.
- `ExifReader` / `ExifKit.readFile` / `ExifKit.readBytes`: a dependency-free Dart reader for
  JPEG, PNG (`eXIf` chunk) and WebP (`EXIF` chunk): IFD0, Exif, GPS and the IFD1 thumbnail,
  little- and big-endian, with the same tag strings as ExifInterface. `JpegExifReader` is the
  JPEG-only part. Works in unit tests and on any platform with `dart:io`.
- Sealed, typed errors (`ExifFileNotFoundException`, `ExifAccessDeniedException`,
  `ExifWriteNotAllowedException`, `ExifUnsupportedFormatException`, ...).

## Install

```yaml
dependencies:
  exif_kit: ^0.2.0
```

## Usage

```dart
import 'package:exif_kit/exif_kit.dart';

Future<void> demo(String photoPath) async {
  final exif = await ExifKit.read(photoPath);
  print('${exif.make} ${exif.model}, ISO ${exif.iso}, f/${exif.fNumber}');
  print('Taken ${exif.dateTimeOriginal} (UTC ${exif.dateTimeOriginalUtc})');
  if (exif.hasGps) print('At ${exif.latitude}, ${exif.longitude}');
  print('Rotate by ${exif.rotationDegrees} degrees to display upright');

  // Edits: the path must be a file this app may write.
  await ExifKit.setGps(photoPath, latitude: 36.7538, longitude: 3.0588, altitude: 12);
  await ExifKit.setDateTimeOriginal(photoPath, DateTime(2026, 3, 1, 9, 30),
      offset: const Duration(hours: 1));

  // Several edits in one save.
  await ExifKit.write(
    photoPath,
    ExifChanges()
      ..strip() // keeps orientation by default
      ..set(ExifTag.copyright, '(c) 2026 Me'),
  );
}
```

### Sharing photos safely

A photo's metadata can say where and when it was taken, and by which device. Two kinds of
field matter most before an image leaves the device:

- **Location.** GPS coordinates point to a home, a school or a daily route, often to within a
  few metres. Altitude, GPS time stamps and direction narrow it further.
- **Time-zone offset.** `OffsetTimeOriginal` (`+01:00`, `-05:30`, ...) is not just a time
  detail: on its own it narrows down the region or country the photo was taken in. The GPS
  date and time stamps are in UTC, so next to the local capture time they give the offset
  back.

Treat both as sensitive data. **Reading** them is opt-in on Android 10+: MediaStore redacts GPS
unless the app holds `ACCESS_MEDIA_LOCATION` and passes `requireOriginal: true` (see
[Content URIs](#content-uris)). Only ask for that permission if your app needs the location.

**Before sharing**, make a cleaned copy:

```dart
final report = await ExifKit.prepareForSharing(
  pickedFilePath,                       // never modified
  '${(await getTemporaryDirectory()).path}/share.jpg',
  policy: const ExifSharePolicy(
    location: ExifLocationPolicy.coarsen(2), // ~1 km; .remove (default) or .keep
    dates: ExifDatePolicy.dateOnly,          // keep the day, time -> 00:00:00
  ),
);
// Show the user what was stripped:
print('Removed: ${report.removed}');            // [GPSAltitude, OffsetTimeOriginal, ...]
print('Changed: ${report.changed.keys}');       // [DateTimeOriginal, GPSLatitude, ...]
```

`ExifSharePolicy.standard` (the default) is privacy-first:

| Field | Default | What it covers |
|---|---|---|
| `location` | `remove` | every GPS tag. `coarsen(n)` rounds lat/long to `n` decimals (2 ~ 1.1 km, 1 ~ 11 km, 0 ~ 111 km) and drops altitude, GPS date/time, speed, direction, destination and processing method |
| `removeTimeZone` | `true` | `OffsetTime`, `OffsetTimeOriginal`, `OffsetTimeDigitized`, `GPSTimeStamp`, `GPSDateStamp` |
| `dates` | `keep` | `dateOnly` keeps the day and sets the time to `00:00:00`; `remove` drops every date, offset and sub-second tag |
| `removeDeviceIds` | `true` | `BodySerialNumber`, `LensSerialNumber`, `ImageUniqueID`, `CameraOwnerName` |
| `removeOwner` | `true` | `Artist`, `ImageDescription`, `UserComment` |
| `keepCopyright` | `true` | `Copyright` is usually meant to travel with the image |
| `keepOrientation` | `true` | removing it makes the image display sideways |

Whenever a policy removes anything, `MakerNote` and `Xmp` go too, since they can hold copies of
serials, GPS and dates. Camera make/model and exposure settings stay. `ExifSharePolicy.strict`
removes every tag ExifInterface knows except orientation and the size tags (like `strip`).

The destination must be an absolute path the app can write, different from the source; the
source must be a file path (copy a `content://` image to a file first). The report compares the
copy before and after, so it lists what is really gone. If a step fails, the copy is deleted.

To build the edits without touching a file (for a preview, or your own pipeline), use the pure
`ExifChanges.forSharing(exifData, policy)` or `changes.applySharePolicy(exifData, policy)`,
which returns the planned report.

**Limitation:** ExifInterface keeps (and rewrites) the embedded EXIF thumbnail, a small copy of
the original picture; if you cropped or edited the image, re-encode it before sharing.

### Content URIs

```dart
// Reading a MediaStore / document URI works on Android.
final exif = await ExifKit.read(
  'content://media/external/images/media/42',
  requireOriginal: true, // needs ACCESS_MEDIA_LOCATION on Android 10+
);
```

Reading another app's image needs `READ_MEDIA_IMAGES` (API 33+, `READ_EXTERNAL_STORAGE`
before). Without it, and for `requireOriginal: true` without `ACCESS_MEDIA_LOCATION`, `read`
throws `ExifAccessDeniedException`. Files that are not JPEG, PNG, WebP, HEIF or DNG throw
`ExifUnsupportedFormatException`.

### Writing needs a writable file path

`write`, `setGps`, `removeGps`, `setOrientation`, `setDateTimeOriginal` and `strip` edit the file
in place, so they need an **absolute file path that your app is allowed to write**: a file in
your app's own directories (`getApplicationDocumentsDirectory()`, the cache, `systemTemp`), or a
shared-storage file your app created or has write access to. They do **not** accept
`content://` URIs and throw `ExifWriteNotAllowedException` for them, and for files the app
cannot write. To edit a picked image, copy it to a file you own, edit that copy, then save it
where it needs to go (for example through MediaStore).

### Pure-Dart reader

```dart
final data = ExifReader.read(bytes); // JPEG, PNG or WebP, any platform
final thumb = ExifReader.thumbnail(bytes);
```

## Limitations

- Android only; iOS not supported. On other platforms only reading JPEG, PNG and WebP works, through
  the pure-Dart reader; writes throw `ExifUnsupportedPlatformException`.
- Writing is limited to JPEG, PNG and WebP (ExifInterface cannot save HEIF, DNG or raw files).
- `strip` removes the tags ExifInterface knows (including GPS, dates, camera, lens and body
  serials, owner, user comment, maker note and XMP), but ExifInterface re-writes the embedded
  EXIF thumbnail, which is a small copy of the original picture. Re-encode the image if you need
  that gone too.
- The pure-Dart reader handles JPEG, PNG and WebP (not HEIF, see #3) and a core tag set (IFD0,
  Exif, GPS, IFD1 thumbnail).
  It does not parse maker notes, XMP or IPTC.
- On Android 10+ GPS tags in media URIs are redacted unless the app holds
  `ACCESS_MEDIA_LOCATION` and passes `requireOriginal: true`. Redacted GPS arrives as zeros
  with empty reference tags; `latitude`, `longitude` and `hasGps` treat that as no GPS, but the
  raw zero strings stay in `tags`.
- The example app has an emulator integration test (`example/integration_test/`, run with
  `dart run tool/run_on_device.dart <applicationId>` from `example/`). It writes and re-reads
  GPS, orientation and dates, strips them, checks the result against the pure-Dart reader, and
  reads the image back through a MediaStore `content://` URI with and without the media
  permissions.

**Tested on:** Android Emulator, Pixel 10 system image (`sdk_gphone16k_x86_64`), API 37. Not yet
tested on a physical phone or with HEIF/DNG camera files.

## Data sources

The JPEG files in `test/fixtures/` are synthetic solid-colour images created for this package
by `test/fixtures/generate_fixtures.py`, with EXIF written by
[Pillow](https://python-pillow.org/) (used only as a tool; no Pillow code or images are
shipped). No third-party images are included. `example/assets/sample.jpg` is a copy of
`test/fixtures/pillow_ii.jpg`.

## License

MIT. See [LICENSE](LICENSE).

Made by [Abdeldjalil Chougui](https://abdeldjalilchougui.biz/).
