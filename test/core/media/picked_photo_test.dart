import 'package:flutter_test/flutter_test.dart';
import 'package:ssm/core/media/picked_photo.dart';

PickedPhoto _photo(String fileName, {int sizeBytes = 1}) =>
    PickedPhoto(path: '/tmp/$fileName', fileName: fileName, sizeBytes: sizeBytes);

void main() {
  group('PickedPhoto.extension', () {
    test('returns lower-case extension without the dot', () {
      expect(_photo('photo.JPG').extension, 'jpg');
    });

    test('lower-cases mixed-case extensions', () {
      expect(_photo('scan.PNG').extension, 'png');
    });

    test('returns empty string when the name has no dot', () {
      expect(_photo('nodot').extension, '');
    });

    test('uses only the last segment after the final dot', () {
      expect(_photo('archive.tar.webp').extension, 'webp');
    });
  });

  group('PickedPhoto.mimeSubtype', () {
    test('jpg is sent as jpeg', () {
      expect(_photo('a.jpg').mimeSubtype, 'jpeg');
    });

    test('jpeg stays jpeg', () {
      expect(_photo('a.jpeg').mimeSubtype, 'jpeg');
    });

    test('png stays png', () {
      expect(_photo('a.png').mimeSubtype, 'png');
    });

    test('webp stays webp', () {
      expect(_photo('a.webp').mimeSubtype, 'webp');
    });
  });

  group('PickedPhoto.issueFor', () {
    const int limit = 10 * 1024 * 1024; // 10 MB

    test('null when extension is allowed and file is within the limit', () {
      for (final String name in <String>['a.jpg', 'a.jpeg', 'a.png', 'a.webp']) {
        expect(
          _photo(name, sizeBytes: limit).issueFor(maxBytes: limit),
          isNull,
          reason: name,
        );
      }
    });

    test('unsupportedType for an extension that is not allowed', () {
      expect(
        _photo('scan.heic', sizeBytes: 1).issueFor(maxBytes: limit),
        PhotoIssue.unsupportedType,
      );
      expect(
        _photo('nodot', sizeBytes: 1).issueFor(maxBytes: limit),
        PhotoIssue.unsupportedType,
      );
    });

    test('unsupportedType wins over size when both apply', () {
      // A PDF that is also too large must still report unsupportedType first.
      expect(
        _photo('a.pdf', sizeBytes: limit + 1).issueFor(maxBytes: limit),
        PhotoIssue.unsupportedType,
      );
    });

    test('tooLarge when extension is allowed but file exceeds the limit', () {
      expect(
        _photo('a.jpg', sizeBytes: limit + 1).issueFor(maxBytes: limit),
        PhotoIssue.tooLarge,
      );
    });

    test('exactly at the limit is accepted', () {
      expect(
        _photo('a.png', sizeBytes: limit).issueFor(maxBytes: limit),
        isNull,
      );
    });
  });
}
