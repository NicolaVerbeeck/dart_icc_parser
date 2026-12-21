import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/clut/color_profile_clut.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

import '../../../support/icc_profile_builder.dart';

/// A 4x4x4 CLUT whose single output is the grid index of the first input.
ColorProfileCLUT _clut() {
  final w = ByteWriter()
    ..bytes([4, 4, 4])
    ..zeros(13)
    ..u8(2)
    ..zeros(3);
  for (var i = 0; i < 4; ++i) {
    for (var j = 0; j < 16; ++j) {
      w.u16((i / 3 * 65535).round());
    }
  }
  final bytes = w.takeBytes();
  return ColorProfileCLUT.fromBytesWithHeader(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
    inputChannelCount: 3,
    outputChannelCount: 1,
  );
}

void main() {
  group('CLUT validation', () {
    for (final (inputs, outputs) in [(0, 3), (16, 3), (3, 0), (3, 16)]) {
      test('rejects $inputs inputs and $outputs outputs', () {
        expect(
          () => ColorProfileCLUT.fromBytes(
            DataStream(data: ByteData(64), length: 64, offset: 0),
            numGridPoints: 2,
            inputChannelCount: inputs,
            outputChannelCount: outputs,
            precision: 1,
          ),
          throwsA(isA<IccFormatException>()),
        );
      });
    }

    test('rejects a grid of 1 point', () {
      expect(
        () => ColorProfileCLUT.fromBytes(
          DataStream(data: ByteData(64), length: 64, offset: 0),
          numGridPoints: 1,
          inputChannelCount: 3,
          outputChannelCount: 3,
          precision: 1,
        ),
        throwsA(isA<IccFormatException>()),
      );
    });

    test('rejects a grid its data cannot hold, without allocating it', () {
      // 255^15 points: far more than any buffer.
      expect(
        () => ColorProfileCLUT.fromBytes(
          DataStream(data: ByteData(64), length: 64, offset: 0),
          numGridPoints: 255,
          inputChannelCount: 15,
          outputChannelCount: 3,
          precision: 2,
        ),
        throwsA(isA<IccFormatException>()),
      );
      // 3x3x3 points of 3 one-byte outputs need 81 bytes.
      expect(
        () => ColorProfileCLUT.fromBytes(
          DataStream(data: ByteData(80), length: 80, offset: 0),
          numGridPoints: 3,
          inputChannelCount: 3,
          outputChannelCount: 3,
          precision: 1,
        ),
        throwsA(isA<IccFormatException>()),
      );
      expect(
        ColorProfileCLUT.fromBytes(
          DataStream(data: ByteData(81), length: 81, offset: 0),
          numGridPoints: 3,
          inputChannelCount: 3,
          outputChannelCount: 3,
          precision: 1,
        ).numGridPoints,
        27,
      );
    });
  });

  // Ported from iccDEV's clut-grid-clamp-inf regression test.
  group('CLUT input clamping', () {
    final clut = _clut();
    final cases = {
      double.infinity: 1.0,
      double.negativeInfinity: 0.0,
      double.nan: 0.0,
      2.0: 1.0,
      -1.0: 0.0,
      0.5: 0.5,
    };
    for (final MapEntry(key: input, value: expected) in cases.entries) {
      test('$input', () {
        final pixel = Float64List.fromList([input, 0.5, 0.5]);
        expect(clut.interpolate3d(pixel)[0], closeTo(expected, 1e-6));
        expect(clut.interpolate3dTetra(pixel)[0], closeTo(expected, 1e-6));
      });
    }
  });
}
