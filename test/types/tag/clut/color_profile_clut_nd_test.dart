import 'dart:math';
import 'dart:typed_data';

import 'package:icc_parser/src/types/tag/clut/color_profile_clut.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

import '../../../support/icc_profile_builder.dart';

ColorProfileCLUT _clut(Clut clut) {
  final w = ByteWriter();
  for (var i = 0; i < 16; ++i) {
    w.u8(i < clut.inputChannels ? clut.gridPoints[i] : 0);
  }
  w
    ..u8(2)
    ..zeros(3);
  for (final v in clut.values) {
    w.u16((v * 65535).round());
  }
  final bytes = w.takeBytes();
  return ColorProfileCLUT.fromBytesWithHeader(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
    inputChannelCount: clut.inputChannels,
    outputChannelCount: clut.outputChannels,
  );
}

/// A multilinear function of the inputs, which multilinear interpolation
/// reproduces exactly between grid points.
List<double> _f(List<double> x) {
  var sum = 0.1;
  for (var i = 0; i < x.length; ++i) {
    sum += x[i] * (i + 1) / (x.length * (x.length + 1));
  }
  final product = x.fold(1.0, (a, b) => a * b);
  return [sum.clamp(0, 1).toDouble(), 0.2 + 0.6 * product];
}

void main() {
  group('Multilinear CLUT interpolation', () {
    for (final grid in [
      [5],
      [3, 4],
      [2, 3, 2, 3, 2],
      [3, 2, 2, 2, 3, 2],
    ]) {
      test('${grid.length} inputs, grid ${grid.join('x')}', () {
        final clut = _clut(Clut.sample(grid, 2, _f));
        final random = Random(grid.length);
        for (var n = 0; n < 200; ++n) {
          final x = [for (final _ in grid) random.nextDouble()];
          final expected = _f(x);
          final actual = clut.interpolateNd(Float64List.fromList(x));
          for (var o = 0; o < 2; ++o) {
            // 16-bit CLUT values: within a few steps of 1/65535.
            expect(actual[o], closeTo(expected[o], 1e-4), reason: '$x');
          }
        }
      });
    }

    test('matches the 3D and 4D interpolation', () {
      for (final grid in [
        [3, 4, 5],
        [3, 3, 2, 4],
      ]) {
        final clut = _clut(Clut.sample(grid, 2, _f));
        final random = Random(7);
        for (var n = 0; n < 200; ++n) {
          final x = Float64List.fromList([
            for (final _ in grid) random.nextDouble() * 1.2 - 0.1,
          ]);
          final reference = grid.length == 3
              ? clut.interpolate3d(x)
              : clut.interpolate4d(x);
          final actual = clut.interpolateNd(x);
          for (var o = 0; o < 2; ++o) {
            expect(actual[o], closeTo(reference[o], 1e-12));
          }
        }
      }
    });

    test('clamps out of range and NaN input to the grid', () {
      final clut = _clut(Clut.sample([3], 1, (x) => [x[0]]));
      expect(clut.interpolateNd(Float64List.fromList([-1]))[0], 0);
      expect(clut.interpolateNd(Float64List.fromList([double.nan]))[0], 0);
      expect(clut.interpolateNd(Float64List.fromList([2]))[0], 1);
      // 16-bit CLUT values: 0.5 is stored as 32768/65535.
      expect(
        clut.interpolateNd(Float64List.fromList([0.25]))[0],
        closeTo(0.25, 1e-4),
      );
    });
  });
}
