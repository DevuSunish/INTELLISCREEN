import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart';

import '../core/errors.dart';

/// Longest side of a stored handwriting photo, in pixels.
const int maxPhotoSide = 2000;

/// Largest picture that is decoded, so a small file cannot fill the memory.
const int _maxPixels = 50 * 1000 * 1000;

/// Re-encodes an uploaded photo as an upright JPEG of moderate size. Nothing
/// but the picture is kept: phone photos can hold the place they were taken.
Future<Uint8List> cleanPhoto(Uint8List upload) async {
  final jpeg = await Isolate.run(() {
    try {
      final decoder = findDecoderForData(upload);
      final info = decoder?.startDecode(upload);
      if (info == null || info.width * info.height > _maxPixels) return null;
      var picture = decoder!.decodeFrame(0);
      if (picture == null) return null;
      picture = bakeOrientation(picture);
      if (picture.width > maxPhotoSide || picture.height > maxPhotoSide) {
        picture = picture.width >= picture.height
            ? copyResize(picture,
                width: maxPhotoSide, interpolation: Interpolation.average)
            : copyResize(picture,
                height: maxPhotoSide, interpolation: Interpolation.average);
      }
      picture.exif = ExifData();
      picture.iccProfile = null;
      picture.textData = null;
      return encodeJpg(picture, quality: 80);
    } catch (_) {
      return null; // Damaged, or not a picture.
    }
  });
  if (jpeg == null) {
    throw const ApiHttpException(422, 'The file is not a usable photo');
  }
  return jpeg;
}
