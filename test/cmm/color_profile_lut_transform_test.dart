import 'dart:io';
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

List<double> _run(
  ColorProfile profile,
  List<double> input, {
  required bool isInput,
  ColorProfileRenderingIntent intent = ColorProfileRenderingIntent.perceptual,
}) {
  final cmm = ColorProfileCmm();
  final steps = cmm.buildTransformations([
    ColorProfileTransform.create(
      profile: profile,
      isInput: isInput,
      intent: intent,
      interpolation: ColorProfileInterpolation.tetrahedral,
      lutType: ColorProfileTransformLutType.color,
      useD2BTags: false,
    ),
  ]);
  return cmm.apply(steps, Float64List.fromList(input));
}

void main() {
  group('LUT transforms', () {
    test('4 inputs to 6 outputs keep every output', () {
      const outputs = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6];
      final builder =
          IccProfileBuilder(
            deviceClass: 'link',
            colorSpace: 'CMYK',
            pcs: '6CLR',
          )..add(
            'A2B0',
            lut16Type(clut: Clut.sample([2, 2, 2, 2], 6, (_) => outputs)),
          );

      final result = _run(_parse(builder.build()), [
        0.2,
        0.4,
        0.6,
        0.8,
      ], isInput: true);

      expect(result, hasLength(6));
      for (var i = 0; i < 6; ++i) {
        expect(result[i], closeTo(outputs[i], 1e-4));
      }
    });

    test('4 inputs to 4 outputs keep the 4th output', () {
      final builder =
          IccProfileBuilder(
            deviceClass: 'link',
            colorSpace: 'CMYK',
            pcs: 'CMYK',
          )..add(
            'A2B0',
            lut16Type(
              clut: Clut.sample([2, 2, 2, 2], 4, (v) => [0.1, 0.2, 0.3, 0.4]),
            ),
          );

      final result = _run(_parse(builder.build()), [0, 0, 0, 1], isInput: true);

      expect(result[3], closeTo(0.4, 1e-4));
    });

    test('3 inputs to 1 output', () {
      final builder =
          IccProfileBuilder(
            deviceClass: 'prtr',
            colorSpace: 'GRAY',
            pcs: 'Lab ',
          )..add(
            'B2A0',
            lutBToAType(
              inputChannels: 3,
              outputChannels: 1,
              bCurves: [
                curvIdentityType(),
                curvIdentityType(),
                curvIdentityType(),
              ],
              clut: Clut.sample([3, 3, 3], 1, (lab) => [1 - lab[0]]),
              aCurves: [curvIdentityType()],
            ),
          );

      final result = _run(_parse(builder.build()), [
        0.25,
        0.5,
        0.5,
      ], isInput: false);

      expect(result, hasLength(1));
      expect(result[0], closeTo(0.75, 1e-4));
    });

    test('A v2 CMYK profile alone gives 3 PCS values in perceptual intent', () {
      // The v2 perceptual adjustment of the PCS used to run on all 4 values.
      final bytes = File('test/resources/JapanColor2011Coated.icc')
          .readAsBytesSync();

      final result = _run(_parse(bytes), [0.1, 0.2, 0.3, 0.4], isInput: true);

      expect(result, hasLength(3));
    });
  });
}
