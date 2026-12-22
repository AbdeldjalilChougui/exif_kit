# Contributing to exif_kit

Bug reports, fixes and new tag support are welcome.

## Reporting a bug

Open an issue with:

- the `exif_kit` and Flutter versions,
- the device or emulator and Android version (or the platform, for the pure-Dart reader),
- the image format and, if you can share it, a sample file. Strip anything private first:
  `ExifKit.prepareForSharing` can do that for you.

## Working on the code

```sh
flutter pub get
dart format lib test
flutter analyze
flutter test
```

CI runs the same checks on the oldest supported Flutter (3.24.0) and on the latest stable.

### Tests

- Unit tests in `test/` cover the pure-Dart JPEG reader, `ExifData` parsing, the share
  policy and `ExifChanges`. They run on any machine.
- `test/support/jpeg_builder.dart` writes TIFF/EXIF blocks with exact values, so reader
  tests do not depend on the reader itself.
- The JPEG files in `test/fixtures/` come from `test/fixtures/generate_fixtures.py`
  (Pillow). Re-run it if you change a fixture; do not add third-party photos.
- The plugin's native side is covered by the emulator integration test in
  `example/integration_test/`. From `example/`, run
  `dart run tool/run_on_device.dart <applicationId> [deviceId]`.

### Pull requests

- Keep one change per pull request, with a test that fails without it.
- Add a line to `CHANGELOG.md` under the next version.
- Public API needs dartdoc comments (`public_member_api_docs` is on).
