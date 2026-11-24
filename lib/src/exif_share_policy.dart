import 'dart:math' as math;

import 'exif_tag.dart';

/// What [ExifSharePolicy] does with GPS data.
enum ExifLocationMode {
  /// Remove every GPS tag.
  remove,

  /// Round latitude and longitude, and remove every other GPS tag.
  coarsen,

  /// Leave GPS untouched.
  keep,
}

/// How [ExifSharePolicy] treats location.
///
/// Use [remove] (the default), [keep], or [ExifLocationPolicy.coarsen].
final class ExifLocationPolicy {
  const ExifLocationPolicy._(this.mode, this.decimalPlaces);

  /// Rounds latitude and longitude to [decimalPlaces] decimals of a degree:
  /// 2 is about 1.1 km, 1 about 11 km, 0 about 111 km (north-south; east-west
  /// cells shrink towards the poles). Allowed range 0..4.
  ///
  /// Altitude, GPS date and time stamps, speed, track, image direction,
  /// destination, map datum, processing method and area information are all
  /// removed: only the rounded position is written back.
  const ExifLocationPolicy.coarsen(int this.decimalPlaces)
      : mode = ExifLocationMode.coarsen,
        assert(decimalPlaces >= 0 && decimalPlaces <= maxDecimalPlaces,
            'decimalPlaces must be in 0..$maxDecimalPlaces');

  /// Remove every GPS tag.
  static const remove = ExifLocationPolicy._(ExifLocationMode.remove, null);

  /// Keep GPS as it is.
  static const keep = ExifLocationPolicy._(ExifLocationMode.keep, null);

  /// Largest accepted [decimalPlaces] (about 11 m).
  static const maxDecimalPlaces = 4;

  /// What happens to the location.
  final ExifLocationMode mode;

  /// Decimals kept when [mode] is [ExifLocationMode.coarsen], else null.
  final int? decimalPlaces;

  /// Rounds a position to [decimalPlaces] decimals.
  ///
  /// Halves round away from zero, symmetrically on both hemispheres. `-0.0`
  /// becomes `0.0` (so a point just south of the Equator does not keep its
  /// `S` reference), and `-180` becomes `180` (the same meridian).
  static ({double latitude, double longitude}) round(
    double latitude,
    double longitude,
    int decimalPlaces,
  ) {
    if (decimalPlaces < 0 || decimalPlaces > maxDecimalPlaces) {
      throw ArgumentError.value(
          decimalPlaces, 'decimalPlaces', 'Must be in 0..$maxDecimalPlaces');
    }
    final f = math.pow(10, decimalPlaces).toDouble();
    double r(double v) => (v * f).round() / f + 0.0; // + 0.0 drops -0.0
    final lat = r(latitude).clamp(-90.0, 90.0);
    var lon = r(longitude).clamp(-180.0, 180.0);
    if (lon == -180.0) lon = 180.0;
    return (latitude: lat, longitude: lon);
  }

  @override
  bool operator ==(Object other) =>
      other is ExifLocationPolicy &&
      other.mode == mode &&
      other.decimalPlaces == decimalPlaces;

  @override
  int get hashCode => Object.hash(mode, decimalPlaces);

  @override
  String toString() => mode == ExifLocationMode.coarsen
      ? 'ExifLocationPolicy.coarsen($decimalPlaces)'
      : 'ExifLocationPolicy.${mode.name}';
}

/// How [ExifSharePolicy] treats the date-time tags (`DateTime`,
/// `DateTimeOriginal`, `DateTimeDigitized`).
enum ExifDatePolicy {
  /// Leave dates as they are.
  keep,

  /// Keep the calendar day, set the time to `00:00:00`, and remove the
  /// sub-second tags and `GPSTimeStamp`.
  dateOnly,

  /// Remove every date, time, sub-second and offset tag, plus the GPS date
  /// and time stamps.
  remove,
}

/// Which metadata to remove or normalise before an image leaves the device.
/// See `ExifKit.prepareForSharing` and `ExifChanges.applySharePolicy`.
///
/// The defaults ([standard]) are privacy-first:
///
/// | field | default | effect |
/// |---|---|---|
/// | [location] | remove | every GPS tag |
/// | [removeTimeZone] | true | `OffsetTime*`, plus `GPSTimeStamp`/`GPSDateStamp` (UTC, which give the offset back) |
/// | [dates] | keep | capture dates stay |
/// | [removeDeviceIds] | true | `BodySerialNumber`, `LensSerialNumber`, `ImageUniqueID`, `CameraOwnerName` |
/// | [removeOwner] | true | `Artist`, `ImageDescription`, `UserComment` |
/// | [keepCopyright] | true | `Copyright` stays |
/// | [keepOrientation] | true | `Orientation` stays |
///
/// Whenever a policy removes or normalises anything, the opaque `MakerNote`
/// and `Xmp` blocks are removed too, because they can carry copies of any of
/// the above (serials, GPS, dates).
///
/// Camera make and model, lens model and exposure settings are kept unless
/// [stripAll] is set.
final class ExifSharePolicy {
  /// Creates a policy. Every default is the privacy-first choice.
  const ExifSharePolicy({
    this.location = ExifLocationPolicy.remove,
    this.removeTimeZone = true,
    this.dates = ExifDatePolicy.keep,
    this.removeDeviceIds = true,
    this.removeOwner = true,
    this.keepCopyright = true,
    this.keepOrientation = true,
    this.stripAll = false,
  });

  /// The defaults: no location, no time zone, no serials or owner text;
  /// dates, camera settings, copyright and orientation kept.
  static const standard = ExifSharePolicy();

  /// Removes every metadata tag ExifInterface knows (as `ExifChanges.strip`),
  /// copyright included; keeps orientation and the structural size tags.
  static const strict = ExifSharePolicy(stripAll: true, keepCopyright: false);

  /// What happens to GPS data.
  final ExifLocationPolicy location;

  /// Remove the UTC offset tags. The offset alone narrows down the region a
  /// photo was taken in, and the GPS UTC time stamps let anyone recompute it
  /// from the local capture time, so those go too.
  final bool removeTimeZone;

  /// What happens to the date-time tags.
  final ExifDatePolicy dates;

  /// Remove body and lens serial numbers, the unique image id and the camera
  /// owner name: values that link a photo to one device or person.
  final bool removeDeviceIds;

  /// Remove free text that often names or describes people: `Artist`,
  /// `ImageDescription` and `UserComment`.
  final bool removeOwner;

  /// Keep the `Copyright` notice (true by default: it is usually meant to
  /// travel with the image).
  final bool keepCopyright;

  /// Keep the orientation tag. Leave this true unless the pixels have
  /// already been rotated, or the image will display sideways.
  final bool keepOrientation;

  /// Start by removing every metadata tag ExifInterface knows (see
  /// `ExifChanges.strip`). [location] coarsening, [keepCopyright] and
  /// [keepOrientation] still apply on top; the other fields are moot.
  final bool stripAll;

  /// Whether this policy leaves every tag as it is.
  bool get keepsEverything =>
      !stripAll &&
      location.mode == ExifLocationMode.keep &&
      !removeTimeZone &&
      dates == ExifDatePolicy.keep &&
      !removeDeviceIds &&
      !removeOwner &&
      keepCopyright &&
      keepOrientation;

  /// Checks values that a `const` constructor can only assert, for release
  /// builds. Throws [ArgumentError].
  void validate() {
    final d = location.decimalPlaces;
    if (location.mode == ExifLocationMode.coarsen &&
        (d == null || d < 0 || d > ExifLocationPolicy.maxDecimalPlaces)) {
      throw ArgumentError.value(d, 'location.decimalPlaces',
          'Must be in 0..${ExifLocationPolicy.maxDecimalPlaces}');
    }
  }

  /// Returns a copy with the given fields replaced.
  ExifSharePolicy copyWith({
    ExifLocationPolicy? location,
    bool? removeTimeZone,
    ExifDatePolicy? dates,
    bool? removeDeviceIds,
    bool? removeOwner,
    bool? keepCopyright,
    bool? keepOrientation,
    bool? stripAll,
  }) =>
      ExifSharePolicy(
        location: location ?? this.location,
        removeTimeZone: removeTimeZone ?? this.removeTimeZone,
        dates: dates ?? this.dates,
        removeDeviceIds: removeDeviceIds ?? this.removeDeviceIds,
        removeOwner: removeOwner ?? this.removeOwner,
        keepCopyright: keepCopyright ?? this.keepCopyright,
        keepOrientation: keepOrientation ?? this.keepOrientation,
        stripAll: stripAll ?? this.stripAll,
      );

  /// Tags removed by [removeTimeZone].
  static const timeZoneTags = [
    ExifTag.offsetTime,
    ExifTag.offsetTimeOriginal,
    ExifTag.offsetTimeDigitized,
    ExifTag.gpsTimeStamp,
    ExifTag.gpsDateStamp,
  ];

  /// Tags removed by [removeDeviceIds].
  static const deviceIdTags = [
    ExifTag.bodySerialNumber,
    ExifTag.lensSerialNumber,
    ExifTag.imageUniqueId,
    ExifTag.cameraOwnerName,
  ];

  /// Tags removed by [removeOwner].
  static const ownerTags = [
    ExifTag.artist,
    ExifTag.imageDescription,
    ExifTag.userComment,
  ];

  /// Opaque blocks removed whenever the policy removes anything.
  static const opaqueTags = [ExifTag.makerNote, ExifTag.xmp];

  /// The date-time tags handled by [dates].
  static const dateTags = [
    ExifTag.dateTime,
    ExifTag.dateTimeOriginal,
    ExifTag.dateTimeDigitized,
  ];

  /// Sub-second tags, removed by [ExifDatePolicy.dateOnly] and
  /// [ExifDatePolicy.remove].
  static const subSecTags = [
    ExifTag.subSecTime,
    ExifTag.subSecTimeOriginal,
    ExifTag.subSecTimeDigitized,
  ];

  /// Tags kept by `strip` because the image needs them to decode or lay out.
  static const structuralTags = {
    ExifTag.imageWidth,
    ExifTag.imageLength,
    ExifTag.xResolution,
    ExifTag.yResolution,
    ExifTag.resolutionUnit,
    ExifTag.pixelXDimension,
    ExifTag.pixelYDimension,
    ExifTag.colorSpace,
    ExifTag.exifVersion,
  };

  @override
  bool operator ==(Object other) =>
      other is ExifSharePolicy &&
      other.location == location &&
      other.removeTimeZone == removeTimeZone &&
      other.dates == dates &&
      other.removeDeviceIds == removeDeviceIds &&
      other.removeOwner == removeOwner &&
      other.keepCopyright == keepCopyright &&
      other.keepOrientation == keepOrientation &&
      other.stripAll == stripAll;

  @override
  int get hashCode => Object.hash(location, removeTimeZone, dates,
      removeDeviceIds, removeOwner, keepCopyright, keepOrientation, stripAll);

  @override
  String toString() => 'ExifSharePolicy(location: $location, '
      'removeTimeZone: $removeTimeZone, dates: ${dates.name}, '
      'removeDeviceIds: $removeDeviceIds, removeOwner: $removeOwner, '
      'keepCopyright: $keepCopyright, keepOrientation: $keepOrientation, '
      'stripAll: $stripAll)';
}

/// One tag that a share policy changed or added.
final class ExifTagChange {
  /// Creates a change.
  const ExifTagChange(this.before, this.after);

  /// The value before, or null when the tag was added.
  final String? before;

  /// The value after.
  final String after;

  @override
  bool operator ==(Object other) =>
      other is ExifTagChange && other.before == before && other.after == after;

  @override
  int get hashCode => Object.hash(before, after);

  @override
  String toString() => '$before -> $after';
}

/// What preparing an image for sharing did, tag by tag, so an app can show
/// the user what was stripped.
final class ExifShareReport {
  /// Creates a report.
  ExifShareReport({
    required Iterable<String> removed,
    required Map<String, ExifTagChange> changed,
  })  : removed = List.unmodifiable(removed.toList()..sort()),
        changed = Map.unmodifiable(Map.fromEntries(
            changed.entries.toList()..sort((a, b) => a.key.compareTo(b.key))));

  /// Compares the tag maps of the same image before and after.
  factory ExifShareReport.compare(
    Map<String, String> before,
    Map<String, String> after,
  ) =>
      ExifShareReport(
        removed: [
          for (final tag in before.keys)
            if (!after.containsKey(tag)) tag
        ],
        changed: {
          for (final e in after.entries)
            if (before[e.key] != e.value)
              e.key: ExifTagChange(before[e.key], e.value)
        },
      );

  /// Tags that were present and are gone, sorted by name.
  final List<String> removed;

  /// Tags whose value changed or that were added, sorted by name.
  final Map<String, ExifTagChange> changed;

  /// Whether nothing was removed or changed.
  bool get isEmpty => removed.isEmpty && changed.isEmpty;

  /// Whether any GPS tag was removed or changed.
  bool get touchedLocation =>
      [...removed, ...changed.keys].any((t) => t.startsWith(ExifTag.gpsPrefix));

  @override
  String toString() => 'ExifShareReport(removed: $removed, changed: $changed)';
}
