import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_curve.dart';
import 'package:test/test.dart';

import '../../../utils/data_stream_test.dart';

/// A one-entry curve: a gamma stored as u8Fixed8Number in 16 bits.
ColorProfileTagCurve _gamma(int raw) =>
    ColorProfileTagCurve(Float64List.fromList([raw / 65535]));

void main() {
  group('ColorProfileTagCurve', () {
    test('Test invalid signature throws', () {
      expect(
        () => ColorProfileTagCurve.fromBytes(
          dataStreamOf([0, 0, 0, 0, 0, 0, 0, 0]),
          entrySize: 1,
        ),
        throwsA(isA<InvalidSignatureException>()),
      );
    });

    test('a one-entry curve is identity only for gamma 1', () {
      expect(_gamma(256).isIdentity, isTrue);
      expect(_gamma(460).isIdentity, isFalse);
      expect(_gamma(563).isIdentity, isFalse);
    });

    test('a one-entry curve applies its gamma', () {
      expect(_gamma(512).apply(0.5), closeTo(0.25, 1e-12));
    });

    test('NaN and infinite input are clamped as in iccDEV', () {
      final curve = ColorProfileTagCurve(Float64List.fromList([0.1, 0.5, 0.9]));
      expect(curve.apply(double.nan), closeTo(0.1, 1e-12));
      expect(curve.apply(double.negativeInfinity), closeTo(0.1, 1e-12));
      expect(curve.apply(double.infinity), closeTo(0.9, 1e-12));
      expect(curve.apply(-1), closeTo(0.1, 1e-12));
      expect(curve.apply(2), closeTo(0.9, 1e-12));
    });
  });
}
