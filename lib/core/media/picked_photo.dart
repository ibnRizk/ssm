import 'package:equatable/equatable.dart';

/// Where a photo comes from.
enum PhotoSource { camera, gallery }

/// Why an upload would be refused before it's even sent.
enum PhotoIssue { tooLarge, unsupportedType }

/// A photo picked on the device, to upload with a request. Feature rules
/// (how many, how large) are checked with [issueFor].
class PickedPhoto extends Equatable {
  /// Where the picked file lives on the device.
  final String path;
  final String fileName;
  final int sizeBytes;

  const PickedPhoto({
    required this.path,
    required this.fileName,
    required this.sizeBytes,
  });

  /// The formats the backend accepts (it checks the real MIME type).
  static const Set<String> allowedExtensions = <String>{
    'jpg',
    'jpeg',
    'png',
    'webp',
  };

  /// Lower-case, without the dot; empty when the name has none.
  String get extension {
    final int dot = fileName.lastIndexOf('.');
    return dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  }

  /// The MIME subtype to upload as — `jpg` is sent as the registered
  /// `image/jpeg`.
  String get mimeSubtype => extension == 'jpg' ? 'jpeg' : extension;

  /// Why the backend would refuse this photo under a [maxBytes] limit, or
  /// null when it's fine.
  PhotoIssue? issueFor({required int maxBytes}) {
    if (!allowedExtensions.contains(extension)) {
      return PhotoIssue.unsupportedType;
    }
    if (sizeBytes > maxBytes) return PhotoIssue.tooLarge;
    return null;
  }

  @override
  List<Object?> get props => [path, fileName, sizeBytes];
}
