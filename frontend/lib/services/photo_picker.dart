import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api_client.dart';

/// Takes a photo with the device's camera app, or picks one from its gallery.
class PhotoPicker {
  /// Replaceable, so tests can run without a camera.
  static PhotoPicker shared = PhotoPicker();

  /// The file's path, or null when the person goes back without a photo.
  Future<String?> pick({required bool camera}) async {
    try {
      final file = await ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        // Sharp enough to study the writing, small enough for the database.
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );
      return file?.path;
    } on PlatformException {
      throw ApiException(
        camera
            ? 'The camera could not be opened.'
            : 'The gallery could not be opened.',
      );
    }
  }
}
