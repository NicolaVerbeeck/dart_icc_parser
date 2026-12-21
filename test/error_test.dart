import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:test/test.dart';

void main() {
  group('Error tests', () {
    test('Test MissingTagException', () {
      final exception = MissingTagException(ICCColorProfileTag.icSigAToB0Tag);
      expect(
        exception.toString(),
        "Missing required tag: ${ICCColorProfileTag.icSigAToB0Tag}",
      );
    });

    test('Test BadSpaceLinkException', () {
      const exception = BadSpaceLinkException();
      expect(exception.toString(), "Bad space link");
    });

    test('Test InvalidSignatureException', () {
      const exception = InvalidSignatureException(expected: 1, got: 2);
      expect(exception.toString(), "Invalid signature: expected 1, got 2");
    });

    test('Test IccFormatException', () {
      const exception = IccFormatException('Bad curve');
      expect(exception, isA<FormatException>());
      expect(exception.message, 'Bad curve');
      expect(exception.offset, isNull);
      expect(exception.source, isNull);
      expect(exception.toString(), 'IccFormatException: Bad curve');
    });

    test('Test IccFormatException with an offset', () {
      const exception = IccFormatException('Bad curve', offset: 12);
      expect(exception.offset, 12);
      expect(
        exception.toString(),
        'IccFormatException: Bad curve (at byte 12)',
      );
    });

    test('Test UnsupportedProfileException', () {
      const exception = UnsupportedProfileException('No spectral data');
      expect(exception.message, 'No spectral data');
      expect(
        exception.toString(),
        'UnsupportedProfileException: No spectral data',
      );
    });
  });
}
