import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_curve.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_parametric_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_a_to_b.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_b_to_a.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

import '../../../support/icc_profile_builder.dart';
import '../../../utils/data_stream_test.dart';

DataStream _stream(Uint8List bytes) => DataStream(
  data: ByteData.sublistView(bytes),
  length: bytes.length,
  offset: 0,
);

/// The function type of a parametric curve, or -1 for a sampled curve with
/// its number of entries encoded as -(entries + 1).
int _kind(Object curve) => switch (curve) {
  final ColorProfileTagParametricCurve c => c.functionType,
  final ColorProfileTagCurve c => -(c.curve.length + 1),
  _ => throw ArgumentError('$curve'),
};

void main() {
  group('ColorProfileTagLutAToB', () {
    test('Test invalid signature throws', () {
      expect(
        () => ColorProfileTagLutAToB.fromBytes(
          dataStreamOf([0, 0, 0, 0, 0, 0, 0, 0]),
          size: 8,
        ),
        throwsA(isA<InvalidSignatureException>()),
      );
    });

    test('Reads every element into its own slot', () {
      final bytes = lutAToBType(
        inputChannels: 3,
        outputChannels: 3,
        aCurves: [
          paraType(0, [1.5]),
          curvIdentityType(),
          curvGammaType(2),
        ],
        clut: Clut.sample([2, 3, 4], 3, (v) => v),
        mCurves: [
          paraType(1, [2, 1, 0]),
          paraType(2, [2, 1, 0, 0.1]),
          paraType(3, [2, 1, 0, 0.5, 0.1]),
        ],
        matrix: [1, 2, 3, 4, 5, 6, 7, 8, 9, 0.25, 0.5, 0.75],
        bCurves: [
          curvSampled(5, (x) => x),
          curvSampled(6, (x) => x),
          curvSampled(7, (x) => x),
        ],
      );
      final tag = ColorProfileTagLutAToB.fromBytes(
        _stream(bytes),
        size: bytes.length,
      );

      expect(tag.aCurves!.map(_kind), [0, -1, -2]);
      expect(tag.mCurves!.map(_kind), [1, 2, 3]);
      expect(tag.bCurves!.map(_kind), [-6, -7, -8]);
      expect(tag.clut!.gridPoints, [2, 3, 4]);
    });

    test('Aligns every curve of a set on 4 bytes', () {
      // One-entry curves are 14 bytes long, so each is followed by 2 bytes
      // of padding.
      final bytes = lutAToBType(
        inputChannels: 4,
        outputChannels: 3,
        aCurves: [
          curvGammaType(1.5),
          curvGammaType(1.6),
          curvGammaType(1.7),
          paraType(0, [1.8]),
        ],
        clut: Clut.sample([2, 2, 2, 2], 3, (v) => v.sublist(0, 3)),
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      );
      final tag = ColorProfileTagLutAToB.fromBytes(
        _stream(bytes),
        size: bytes.length,
      );

      expect(tag.aCurves!.map(_kind), [-2, -2, -2, 0]);
    });

    test('lutBtoA reads the B curves on the input side', () {
      final bytes = lutBToAType(
        inputChannels: 3,
        outputChannels: 4,
        bCurves: [
          paraType(0, [1.1]),
          paraType(0, [1.2]),
          paraType(0, [1.3]),
        ],
        matrix: [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0],
        mCurves: [curvGammaType(2), curvGammaType(2), curvGammaType(2)],
        clut: Clut.sample([3, 3, 3], 4, (v) => [...v, 0.5]),
        aCurves: [
          curvSampled(4, (x) => x),
          curvSampled(4, (x) => x),
          curvSampled(4, (x) => x),
          curvSampled(4, (x) => x),
        ],
      );
      final tag = ColorProfileTagLutBToA.fromBytes(
        _stream(bytes),
        size: bytes.length,
      );

      expect(tag.bCurves!.map(_kind), [0, 0, 0]);
      expect(tag.mCurves!.map(_kind), [-2, -2, -2]);
      expect(tag.aCurves!.map(_kind), [-5, -5, -5, -5]);
    });
  });
}
