/// EXIF tag names as used by androidx ExifInterface, for [ExifData.tags] and
/// `ExifChanges.set`.
abstract final class ExifTag {
  /// Camera maker.
  static const make = 'Make';

  /// Camera model.
  static const model = 'Model';

  /// Orientation, `1`-`8`.
  static const orientation = 'Orientation';

  /// Software that produced the file.
  static const software = 'Software';

  /// Last modification date, `YYYY:MM:DD HH:MM:SS`.
  static const dateTime = 'DateTime';

  /// Capture date, `YYYY:MM:DD HH:MM:SS`.
  static const dateTimeOriginal = 'DateTimeOriginal';

  /// Digitisation date, `YYYY:MM:DD HH:MM:SS`.
  static const dateTimeDigitized = 'DateTimeDigitized';

  /// UTC offset of [dateTime], `+HH:MM`.
  static const offsetTime = 'OffsetTime';

  /// UTC offset of [dateTimeOriginal], `+HH:MM`.
  static const offsetTimeOriginal = 'OffsetTimeOriginal';

  /// UTC offset of [dateTimeDigitized], `+HH:MM`.
  static const offsetTimeDigitized = 'OffsetTimeDigitized';

  /// Fractional seconds of [dateTime], as digits.
  static const subSecTime = 'SubSecTime';

  /// Fractional seconds of [dateTimeOriginal], as digits.
  static const subSecTimeOriginal = 'SubSecTimeOriginal';

  /// Fractional seconds of [dateTimeDigitized], as digits.
  static const subSecTimeDigitized = 'SubSecTimeDigitized';

  /// Image description.
  static const imageDescription = 'ImageDescription';

  /// Photographer.
  static const artist = 'Artist';

  /// Copyright notice.
  static const copyright = 'Copyright';

  /// Owner name.
  static const cameraOwnerName = 'CameraOwnerName';

  /// Body serial number.
  static const bodySerialNumber = 'BodySerialNumber';

  /// Lens serial number.
  static const lensSerialNumber = 'LensSerialNumber';

  /// Unique image id written by some cameras.
  static const imageUniqueId = 'ImageUniqueID';

  /// Free-text user comment.
  static const userComment = 'UserComment';

  /// Opaque manufacturer data block (may hold serials, GPS, dates).
  static const makerNote = 'MakerNote';

  /// Embedded XMP packet (may duplicate GPS, dates, owner).
  static const xmp = 'Xmp';

  /// Lens maker.
  static const lensMake = 'LensMake';

  /// Lens model.
  static const lensModel = 'LensModel';

  /// Focal length for a 35 mm film camera, in whole millimetres (0 = unknown).
  static const focalLengthIn35mmFilm = 'FocalLengthIn35mmFilm';

  /// Exposure time in seconds.
  static const exposureTime = 'ExposureTime';

  /// Aperture f-number.
  static const fNumber = 'FNumber';

  /// ISO sensitivity.
  static const photographicSensitivity = 'PhotographicSensitivity';

  /// Legacy name of [photographicSensitivity].
  static const isoSpeedRatings = 'ISOSpeedRatings';

  /// Focal length in millimetres.
  static const focalLength = 'FocalLength';

  /// Width in pixels.
  static const imageWidth = 'ImageWidth';

  /// Height in pixels.
  static const imageLength = 'ImageLength';

  /// Valid image width.
  static const pixelXDimension = 'PixelXDimension';

  /// Valid image height.
  static const pixelYDimension = 'PixelYDimension';

  /// Horizontal resolution.
  static const xResolution = 'XResolution';

  /// Vertical resolution.
  static const yResolution = 'YResolution';

  /// Unit of [xResolution] and [yResolution].
  static const resolutionUnit = 'ResolutionUnit';

  /// Colour space.
  static const colorSpace = 'ColorSpace';

  /// EXIF version.
  static const exifVersion = 'ExifVersion';

  /// Prefix shared by every GPS tag name.
  static const gpsPrefix = 'GPS';

  /// `N` or `S`.
  static const gpsLatitudeRef = 'GPSLatitudeRef';

  /// Latitude as degrees, minutes, seconds rationals.
  static const gpsLatitude = 'GPSLatitude';

  /// `E` or `W`.
  static const gpsLongitudeRef = 'GPSLongitudeRef';

  /// Longitude as degrees, minutes, seconds rationals.
  static const gpsLongitude = 'GPSLongitude';

  /// `0` above sea level, `1` below.
  static const gpsAltitudeRef = 'GPSAltitudeRef';

  /// Altitude in metres.
  static const gpsAltitude = 'GPSAltitude';

  /// UTC time of the GPS fix, `HH:MM:SS`.
  static const gpsTimeStamp = 'GPSTimeStamp';

  /// UTC date of the GPS fix, `YYYY:MM:DD`.
  static const gpsDateStamp = 'GPSDateStamp';
}
