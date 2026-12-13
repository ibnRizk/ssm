import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../error/exceptions.dart';
import 'picked_photo.dart';

/// The device camera and photo gallery.
abstract class PhotoPickerDataSource {
  /// At most [limit] photos (one from the camera). Empty when the customer
  /// cancelled. Throws [MediaPickerException] when the camera or gallery
  /// couldn't be opened.
  Future<List<PickedPhoto>> pick(PhotoSource source, {required int limit});
}

class PhotoPickerDataSourceImpl implements PhotoPickerDataSource {
  final ImagePicker picker;

  PhotoPickerDataSourceImpl({ImagePicker? picker})
    : picker = picker ?? ImagePicker();

  /// Legible for a shopping list or a product shelf, and a phone photo
  /// shrunk to it lands well under the upload limit. Asking for a resize
  /// also makes iOS hand over a JPEG instead of a HEIC the backend refuses.
  static const double _maxDimension = 2048;
  static const int _quality = 85;

  @override
  Future<List<PickedPhoto>> pick(
    PhotoSource source, {
    required int limit,
  }) async {
    if (limit <= 0) return const <PickedPhoto>[];
    final List<XFile> files;
    try {
      files = switch (source) {
        PhotoSource.camera => <XFile>[?await _single(ImageSource.camera)],
        // The platform picker treats a limit of 1 as invalid.
        PhotoSource.gallery when limit == 1 => <XFile>[
          ?await _single(ImageSource.gallery),
        ],
        PhotoSource.gallery => await picker.pickMultiImage(
          maxWidth: _maxDimension,
          maxHeight: _maxDimension,
          imageQuality: _quality,
          limit: limit,
        ),
      };
    } on PlatformException catch (error) {
      throw MediaPickerException(message: error.message);
    }
    return <PickedPhoto>[
      for (final XFile file in files.take(limit))
        PickedPhoto(
          path: file.path,
          fileName: file.name,
          sizeBytes: await file.length(),
        ),
    ];
  }

  Future<XFile?> _single(ImageSource source) => picker.pickImage(
    source: source,
    maxWidth: _maxDimension,
    maxHeight: _maxDimension,
    imageQuality: _quality,
  );
}
