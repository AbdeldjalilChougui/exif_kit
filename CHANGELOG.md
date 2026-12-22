## 0.2.0

- `ExifKit.prepareForSharing(source, destination, {policy})`: copies an image, removes or
  normalises sensitive metadata on the copy only, and returns an `ExifShareReport` of the tags
  actually removed or changed. Refuses `source == destination` (including via `..` or a
  symbolic link) and deletes the copy if a step fails.
- `ExifSharePolicy` with privacy-first defaults (`standard`) and a `strict` preset: location
  remove / coarsen to N decimals / keep, time-zone offset removal (plus GPS UTC stamps), dates
  keep / date-only / remove, device ids, owner text, copyright, orientation.
- `ExifChanges.forSharing` / `ExifChanges.applySharePolicy`: the pure policy-to-edits step,
  unit-testable without a device. `ExifChanges.replaceGps` writes a position after removing
  every other GPS tag.
- The pure-Dart reader now reads PNG (`eXIf` chunk) and WebP (`EXIF` chunk) as well as JPEG,
  through the new `ExifReader`. `ExifKit.readFile`, `ExifKit.readBytes`, `ExifKit.thumbnail` and
  the non-Android fallback of `ExifKit.read` use it. Image size comes from `IHDR` / `VP8X` /
  `VP8 ` / `VP8L` when the EXIF data has none. `JpegExifReader` is unchanged.
- `ExifData.lensMake`, `ExifData.lensModel` and `ExifData.focalLengthIn35mmFilm` (`null` when
  missing or 0), with `ExifTag.lensMake` and `ExifTag.focalLengthIn35mmFilm`.
- New `ExifTag` constants: `SubSecTime`, `SubSecTimeDigitized`, `LensSerialNumber`,
  `ImageUniqueID`, `UserComment`, `MakerNote`, `Xmp`, resolution, colour space, EXIF version.

## 0.1.0

- Initial release.
