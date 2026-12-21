import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

import '../support/icc_profile_builder.dart';

ColorProfile _parse(Uint8List bytes) => ColorProfile.fromBytes(
  DataStream(
    data: ByteData.sublistView(bytes),
    length: bytes.length,
    offset: 0,
  ),
);

/// A printer profile with the given tags next to its white point.
ColorProfile _printer(Map<String, Uint8List> tags) {
  final builder = IccProfileBuilder(
    deviceClass: 'prtr',
    colorSpace: 'CMYK',
    pcs: 'Lab ',
  )..add('wtpt', xyzType([d50]));
  tags.forEach(builder.add);
  return _parse(builder.build());
}

/// A preview table that halves the lightness.
Uint8List _preview() => lutBToAType(
  inputChannels: 3,
  outputChannels: 3,
  bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
  clut: Clut.sample([3, 3, 3], 3, (pcs) => [pcs[0] / 2, pcs[1], pcs[2]]),
  aCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
);

List<double> _apply(
  ColorProfile profile,
  ColorProfileTransformLutType lutType,
  ColorProfileRenderingIntent intent,
  List<double> pcs,
) {
  final cmm = ColorProfileCmm();
  final steps = cmm.buildTransformations([
    ColorProfileTransform.create(
      profile: profile,
      isInput: false,
      intent: intent,
      interpolation: ColorProfileInterpolation.tetrahedral,
      lutType: lutType,
      useD2BTags: false,
    ),
  ]);
  return cmm.apply(steps, Float64List.fromList(pcs));
}

void main() {
  group('Preview transforms', () {
    test('use the perceptual preview tag when the intent has none', () {
      final profile = _printer({'pre0': _preview()});
      for (final intent in [
        ColorProfileRenderingIntent.perceptual,
        ColorProfileRenderingIntent.icRelativeColorimetric,
        ColorProfileRenderingIntent.saturation,
      ]) {
        final result = _apply(
          profile,
          ColorProfileTransformLutType.preview,
          intent,
          [0.8, 0.5, 0.5],
        );
        expect(result[0], closeTo(0.4, 1e-4), reason: '$intent');
        expect(result[1], closeTo(0.5, 1e-4), reason: '$intent');
        expect(result[2], closeTo(0.5, 1e-4), reason: '$intent');
      }
    });

    test('need a preview tag', () {
      expect(
        () => _apply(
          _printer({}),
          ColorProfileTransformLutType.preview,
          ColorProfileRenderingIntent.icRelativeColorimetric,
          [0.8, 0.5, 0.5],
        ),
        throwsA(isA<MissingTagException>()),
      );
    });
  });

  group('Gamut transforms', () {
    test('need a gamut tag', () {
      expect(
        () => _apply(
          _printer({'pre0': _preview()}),
          ColorProfileTransformLutType.gamut,
          ColorProfileRenderingIntent.perceptual,
          [0.8, 0.5, 0.5],
        ),
        throwsA(isA<MissingTagException>()),
      );
    });
  });
}
