import 'exif_data.dart';
import 'exif_orientation.dart';
import 'exif_share_policy.dart';
import 'exif_tag.dart';

/// A batch of EXIF edits for `ExifKit.write`.
///
/// On the device the edits are applied in this order: [strip], [removeGps],
/// [setGps], tag removals, tag sets. Later calls on the same tag win.
class ExifChanges {
  /// Creates an empty batch.
  ExifChanges();

  /// The edits that make an image with metadata [current] comply with
  /// [policy]. Pure: no I/O. See [applySharePolicy].
  factory ExifChanges.forSharing(ExifData current, ExifSharePolicy policy) =>
      ExifChanges()..applySharePolicy(current, policy);

  final Map<String, String> _set = {};
  final Set<String> _remove = {};
  Map<String, double>? _gps;
  bool _removeGps = false;
  bool _strip = false;
  bool _keepOrientation = true;

  /// Whether no edit has been recorded.
  bool get isEmpty =>
      _set.isEmpty && _remove.isEmpty && _gps == null && !_removeGps && !_strip;

  /// Sets [tag] (an ExifInterface tag name, see [ExifTag]) to [value].
  void set(String tag, String value) {
    _checkTag(tag);
    _remove.remove(tag);
    _set[tag] = value;
  }

  /// Removes [tag].
  void remove(String tag) {
    _checkTag(tag);
    _set.remove(tag);
    _remove.add(tag);
  }

  /// Writes GPS latitude and longitude in decimal degrees, and optionally
  /// altitude in metres (negative below sea level).
  void setGps({
    required double latitude,
    required double longitude,
    double? altitude,
  }) {
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError.value(latitude, 'latitude', 'Must be in -90..90');
    }
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw ArgumentError.value(longitude, 'longitude', 'Must be in -180..180');
    }
    if (altitude != null && !altitude.isFinite) {
      throw ArgumentError.value(altitude, 'altitude', 'Must be finite');
    }
    _removeGps = false;
    _gps = {
      'latitude': latitude.toDouble(),
      'longitude': longitude.toDouble(),
      if (altitude != null) 'altitude': altitude.toDouble(),
    };
  }

  /// Removes every GPS tag, then writes only this position (and altitude,
  /// when given). Unlike [setGps], no other GPS tag (time stamps, speed,
  /// direction, processing method, ...) survives.
  void replaceGps({
    required double latitude,
    required double longitude,
    double? altitude,
  }) {
    setGps(latitude: latitude, longitude: longitude, altitude: altitude);
    _removeGps = true;
  }

  /// Removes every GPS tag.
  void removeGps() {
    _gps = null;
    _removeGps = true;
  }

  /// Sets the orientation tag.
  void setOrientation(ExifOrientation orientation) =>
      set(ExifTag.orientation, '${orientation.value}');

  /// Sets `DateTimeOriginal` from the wall-clock fields of [dateTime], plus
  /// `OffsetTimeOriginal` when [offset] is given and `SubSecTimeOriginal`
  /// when [dateTime] has milliseconds. Tags not set are removed so no stale
  /// offset remains.
  void setDateTimeOriginal(DateTime dateTime, {Duration? offset}) {
    if (offset != null) {
      if (offset.inSeconds % 60 != 0 || offset.inMinutes.abs() > 14 * 60) {
        throw ArgumentError.value(
            offset, 'offset', 'Must be whole minutes within +-14 hours');
      }
    }
    set(ExifTag.dateTimeOriginal, formatExifDate(dateTime));
    if (offset == null) {
      remove(ExifTag.offsetTimeOriginal);
    } else {
      set(ExifTag.offsetTimeOriginal, formatExifOffset(offset));
    }
    if (dateTime.millisecond == 0) {
      remove(ExifTag.subSecTimeOriginal);
    } else {
      set(ExifTag.subSecTimeOriginal,
          dateTime.millisecond.toString().padLeft(3, '0'));
    }
  }

  /// Privacy helper: removes every metadata tag ExifInterface knows,
  /// including GPS, camera serials, owner and dates. Structural tags needed
  /// to decode the image are kept, and so is orientation unless
  /// [keepOrientation] is false. Other edits in this batch are applied after
  /// stripping.
  void strip({bool keepOrientation = true}) {
    _strip = true;
    _keepOrientation = keepOrientation;
  }

  /// Records the edits [policy] asks for, given the image's current metadata
  /// [current] (needed to coarsen the location and to normalise dates), and
  /// returns the planned report: which tags of [current] will be removed or
  /// changed. Pure: no I/O, so it can be unit-tested and shown to the user
  /// before anything is written.
  ///
  /// In the planned report a coarsened `GPSLatitude` / `GPSLongitude` is shown
  /// in decimal degrees; on the device ExifInterface stores it as
  /// degrees/minutes/seconds rationals. Tags the reader does not return
  /// (`MakerNote`, `Xmp`, `UserComment`) are still removed when the policy
  /// says so, but can only be reported when [current] contains them.
  ///
  /// Throws [ArgumentError] for an invalid [policy].
  ExifShareReport applySharePolicy(ExifData current, ExifSharePolicy policy) {
    policy.validate();
    final tags = current.tags;
    void removeAll(Iterable<String> list) => list.forEach(remove);

    if (policy.stripAll) {
      strip(keepOrientation: policy.keepOrientation);
    } else {
      if (!policy.keepsEverything) removeAll(ExifSharePolicy.opaqueTags);
      if (policy.location.mode == ExifLocationMode.remove) removeGps();
      if (policy.removeTimeZone) removeAll(ExifSharePolicy.timeZoneTags);
      switch (policy.dates) {
        case ExifDatePolicy.keep:
          break;
        case ExifDatePolicy.dateOnly:
          for (final tag in ExifSharePolicy.dateTags) {
            final value = tags[tag];
            if (value == null) continue;
            final day = _dayOf(value);
            if (day == null) {
              remove(tag);
            } else {
              set(tag, '$day 00:00:00');
            }
          }
          removeAll(ExifSharePolicy.subSecTags);
          remove(ExifTag.gpsTimeStamp);
        case ExifDatePolicy.remove:
          removeAll(ExifSharePolicy.dateTags);
          removeAll(ExifSharePolicy.subSecTags);
          removeAll(ExifSharePolicy.timeZoneTags);
      }
      if (policy.removeDeviceIds) removeAll(ExifSharePolicy.deviceIdTags);
      if (policy.removeOwner) removeAll(ExifSharePolicy.ownerTags);
      if (!policy.keepCopyright) remove(ExifTag.copyright);
      if (!policy.keepOrientation) remove(ExifTag.orientation);
    }

    if (policy.location.mode == ExifLocationMode.coarsen) {
      final lat = current.latitude;
      final lon = current.longitude;
      if (lat == null || lon == null) {
        removeGps(); // nothing to keep, or only redacted zeros
      } else {
        final p =
            ExifLocationPolicy.round(lat, lon, policy.location.decimalPlaces!);
        replaceGps(latitude: p.latitude, longitude: p.longitude);
      }
    }
    if (policy.stripAll && policy.keepCopyright) {
      final copyright = tags[ExifTag.copyright];
      if (copyright != null && copyright.trim().isNotEmpty) {
        set(ExifTag.copyright, copyright);
      }
    }
    return ExifShareReport.compare(tags, _simulate(tags));
  }

  static final _dayPattern = RegExp(r'^\s*(\d{4})[:\-](\d{2})[:\-](\d{2})');

  /// `YYYY:MM:DD` of an EXIF date, or null when it is not a real date.
  static String? _dayOf(String value) {
    final m = _dayPattern.firstMatch(value);
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (y == 0 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return '${m.group(1)}:${m.group(2)}:${m.group(3)}';
  }

  /// Models what the device does with this batch, in the order documented
  /// on the class. Strip is modelled as "everything but the structural tags
  /// (and orientation)"; GPS positions are written as decimal degrees.
  Map<String, String> _simulate(Map<String, String> tags) {
    final out = Map<String, String>.of(tags);
    if (_strip) {
      out.removeWhere((k, _) =>
          !ExifSharePolicy.structuralTags.contains(k) &&
          !(_keepOrientation && k == ExifTag.orientation));
    }
    if (_removeGps) out.removeWhere((k, _) => k.startsWith(ExifTag.gpsPrefix));
    final gps = _gps;
    if (gps != null) {
      final lat = gps['latitude']!;
      final lon = gps['longitude']!;
      out[ExifTag.gpsLatitude] = '${lat.abs()}';
      out[ExifTag.gpsLatitudeRef] = lat < 0 ? 'S' : 'N';
      out[ExifTag.gpsLongitude] = '${lon.abs()}';
      out[ExifTag.gpsLongitudeRef] = lon < 0 ? 'W' : 'E';
      final alt = gps['altitude'];
      if (alt != null) {
        out[ExifTag.gpsAltitude] = '${alt.abs()}';
        out[ExifTag.gpsAltitudeRef] = alt < 0 ? '1' : '0';
      }
    }
    _remove.forEach(out.remove);
    out.addAll(_set);
    return out;
  }

  /// The platform payload.
  Map<String, Object?> toMap() => {
        'set': Map<String, String>.of(_set),
        'remove': _remove.toList(),
        'gps': _gps == null ? null : Map<String, double>.of(_gps!),
        'removeGps': _removeGps,
        'strip': _strip,
        'keepOrientation': _keepOrientation,
      };

  static void _checkTag(String tag) {
    if (tag.isEmpty) throw ArgumentError.value(tag, 'tag', 'Must not be empty');
  }
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Formats [d] as an EXIF date, `YYYY:MM:DD HH:MM:SS`.
String formatExifDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}:'
    '${_two(d.month)}:${_two(d.day)} ${_two(d.hour)}:${_two(d.minute)}:'
    '${_two(d.second)}';

/// Formats [offset] as an EXIF offset, `+HH:MM` or `-HH:MM`.
String formatExifOffset(Duration offset) {
  final minutes = offset.inMinutes.abs();
  return '${offset.isNegative ? '-' : '+'}${_two(minutes ~/ 60)}:'
      '${_two(minutes % 60)}';
}
