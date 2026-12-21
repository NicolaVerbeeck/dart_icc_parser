import 'dart:math';
import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_parametric_curve.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

import '../../../support/icc_profile_builder.dart';
import '../../../utils/data_stream_test.dart';

ColorProfileTagParametricCurve _curve(int type, List<double> params) =>
    ColorProfileTagParametricCurve(
      functionType: type,
      numberOfParameters: params.length,
      dParam: Float64List.fromList(params),
    );

ColorProfileTagParametricCurve _parse(Uint8List bytes, {int? size}) =>
    ColorProfileTagParametricCurve.fromBytes(
      DataStream(
        data: ByteData.sublistView(bytes),
        length: bytes.length,
        offset: 0,
      ),
      size: size ?? bytes.length,
    );

void main() {
  group('ColorProfileTagParametricCurve', () {
    test('Test invalid signature throws', () {
      expect(
        () => ColorProfileTagParametricCurve.fromBytes(
          dataStreamOf([0, 0, 0, 0, 0, 0, 0, 0]),
          size: 8,
        ),
        throwsA(isA<InvalidSignatureException>()),
      );
    });

    // Ported from iccDEV's parametric-curve-negative-domain regression test.
    group('outside the domain', () {
      const srgb = [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92];

      test('type 0 with a fractional gamma gives 0 for negative input', () {
        final curve = _curve(0, [2.2]);
        expect(curve.apply(-2), 0);
        expect(curve.apply(0.5), closeTo(pow(0.5, 2.2), 1e-12));
      });

      test('type 0 with an integer gamma keeps negative input', () {
        expect(_curve(0, [1]).apply(-2), -2);
      });

      test('types 1 and 2 with a negative a stay finite', () {
        expect(_curve(1, [2.2, -1, 0]).apply(0.5).isFinite, isTrue);
        expect(_curve(2, [2.2, -1, 0, 0.25]).apply(0.5).isFinite, isTrue);
      });

      test('types 3 and 4 with d below the zero crossing give 0 or e', () {
        expect(_curve(3, [...srgb, -0.5]).apply(-0.2), 0);
        expect(_curve(4, [...srgb, -0.5, 0.125, 0]).apply(-0.2), 0.125);
      });

      test('type 3 sRGB still follows its linear part for negative input', () {
        expect(
          _curve(3, [...srgb, 0.04045]).apply(-0.2),
          closeTo(-0.2 / 12.92, 1e-12),
        );
      });

      test('types 1 and 2 with a = 0 give 0 and c', () {
        expect(_curve(1, [2, 0, 0.5]).apply(0.7), 0);
        expect(_curve(2, [2, 0, 0.5, 0.3]).apply(0.7), 0.3);
      });

      test('types 3 and 4 use the power segment from d onwards', () {
        // A curve that jumps at d = 0.5: 0.25 below, 0.5 from d on.
        expect(_curve(3, [1, 1, 0, 0.5, 0.5]).apply(0.5), 0.5);
        expect(_curve(4, [1, 1, 0, 0.5, 0.5, 0, 0]).apply(0.5), 0.5);
      });
    });

    group('parameters', () {
      test('an unknown function type takes the parameters that fit', () {
        final bytes =
            (ByteWriter()
                  ..signature('para')
                  ..u32(0)
                  ..u16(9)
                  ..u16(0)
                  ..s15f16(1)
                  ..s15f16(2)
                  ..s15f16(3))
                .takeBytes();

        final curve = _parse(bytes);

        expect(curve.numberOfParameters, 3);
        expect(curve.dParam, [1, 2, 3]);
        expect(curve.apply(0.3), 0.3);
      });

      test('a tag shorter than its header throws', () {
        // An unknown function type used to get a negative parameter count.
        final bytes =
            (ByteWriter()
                  ..signature('para')
                  ..u32(0)
                  ..u16(9)
                  ..u16(0)
                  ..s15f16(1))
                .takeBytes();

        for (final size in [0, 4, 8, 11]) {
          expect(
            () => _parse(bytes, size: size),
            throwsA(isA<IccFormatException>()),
            reason: 'size $size',
          );
        }
        expect(_parse(bytes, size: 12).numberOfParameters, 0);
      });

      test('a known function type whose parameters do not fit throws', () {
        final bytes = paraType(4, [2.4, 1, 0, 1, 0.5, 0, 0]);

        expect(
          () => _parse(bytes, size: 16),
          throwsA(isA<IccFormatException>()),
        );
      });
    });
  });
}
