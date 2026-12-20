// Compares this library with iccDEV, the ICC's reference implementation, on
// the golden cases in test/resources/golden/expected.json. To regenerate
// them, see tool/golden/generate.dart; `dart run tool/golden/report.dart`
// shows every case, including the skipped ones.

import 'package:test/test.dart';

import 'golden_harness.dart';

const _pcs =
    'PCS values at the ends of a chain use the internal encoding '
    '(XYZ scaled by 32768/65535, v2 Lab for lut16, no v2 perceptual '
    'black point mapping), not v4 Lab and plain XYZ';
const _mCurves = 'mAB/mBA M curves are read as B curves';
const _crash4d = 'the 4D LUT transform reads a CLUT output that does not exist';
const _k4d = 'the 4D lut8/lut16 transform copies only 3 CLUT outputs';
const _gray = 'gray (monochrome TRC) profiles are not supported';
const _nd = 'LUTs with 1, 2 or 5 and more inputs are not supported';
const _out1 =
    'the 3D LUT transform cuts its buffer to the output channel count';
const _gamma = 'one-entry gamma curves are treated as identity';
const _noClip =
    'Lab to XYZ clamps below the CIE linear segment, as iccDEV '
    'did before its #3088';
const _perceptual =
    'matrix/TRC transforms get the v2 perceptual black point '
    'scaling';
const _lutMatrix = 'the lut8/lut16 matrix is not applied to XYZ input';

/// Cases this library does not match yet, with the expected cause. Each fix
/// removes its entries.
const _knownFailures = <String, String>{
  'srgb-v4.toPcs.relative': _mCurves,
  'japancolor.toPcs.perceptual': _noClip,
  'japancolor.toPcs.relative': _pcs,
  'gamma-1.0000000000.toPcs.relative': _pcs,
  'gamma-1.796875.toPcs.relative': '$_pcs; $_gamma',
  'gamma-2.20703125.toPcs.relative': '$_pcs; $_gamma',
  'gamma-2.3984375.toPcs.relative': '$_pcs; $_gamma',
  'para-gamma-2.4.toPcs.perceptual': _pcs,
  'para-gamma-2.4.toPcs.relative': _pcs,
  'lcd-display.toPcs.relative': _pcs,
  'v2-rgb-matrix-trc.toPcs.perceptual': _pcs,
  'v2-rgb-matrix-trc.toPcs.relative': _pcs,
  'v2-gray-trc.toPcs.perceptual': _gray,
  'v2-gray-trc.toPcs.relative': _gray,
  'v2-gray-trc-lab.toPcs.perceptual': _gray,
  'v2-gray-trc-lab.toPcs.relative': _gray,
  'v2-cmyk-lut16.toPcs.perceptual': _pcs,
  'v2-cmyk-lut16.toPcs.relative': _pcs,
  'v4-cmyk-mab.toPcs.perceptual': '$_crash4d; $_mCurves',
  'v4-cmyk-mab.toPcs.relative': '$_crash4d; $_mCurves',
  'v4-gray-lut.toPcs.perceptual': _nd,
  'v4-gray-lut.toPcs.relative': _nd,
  'v4-gray-trc.toPcs.relative': _gray,
  'v4-gray-trc-lab.toPcs.relative': _gray,
  'v2-rgb-lut16-xyz.toPcs.perceptual': _pcs,
  'v4-rgb-mab-xyz.toPcs.perceptual': '$_mCurves; $_pcs',
  'v2-6clr-lut16.toPcs.perceptual': _nd,
  'v2-6clr-lut16.toPcs.relative': _nd,
  'srgb-v4.fromPcs.relative': _mCurves,
  'japancolor.fromPcs.perceptual': _pcs,
  'japancolor.fromPcs.relative': _pcs,
  'gamma-1.0000000000.fromPcs.relative': _pcs,
  'gamma-1.796875.fromPcs.relative': _pcs,
  'gamma-2.20703125.fromPcs.relative': _pcs,
  'gamma-2.3984375.fromPcs.relative': _pcs,
  'para-gamma-2.4.fromPcs.relative': _pcs,
  'lcd-display.fromPcs.relative': _pcs,
  'v2-rgb-matrix-trc.fromPcs.relative': _pcs,
  'v2-gray-trc.fromPcs.relative': _gray,
  'v2-gray-trc-lab.fromPcs.relative': _gray,
  'v2-rgb-lut8.fromPcs.perceptual': _pcs,
  'v2-cmyk-lut16.fromPcs.perceptual': _pcs,
  'v2-cmyk-lut16.fromPcs.relative': _pcs,
  'v4-cmyk-mab.fromPcs.perceptual': _mCurves,
  'v4-cmyk-mab.fromPcs.relative': _mCurves,
  'v4-gray-lut.fromPcs.perceptual': _out1,
  'v4-gray-trc.fromPcs.relative': _gray,
  'v4-gray-trc-lab.fromPcs.relative': _gray,
  'v2-rgb-lut16-xyz.fromPcs.perceptual': '$_pcs; $_lutMatrix',
  'v4-rgb-mab-xyz.fromPcs.perceptual': '$_mCurves; $_pcs',
  'v2-6clr-lut16.fromPcs.perceptual': _pcs,
  'v2-6clr-lut16.fromPcs.relative': _pcs,
  'japancolor.toPcs.perceptual.linear': _noClip,
  'v4-cmyk-mab.toPcs.perceptual.linear': _crash4d,
  'v2-6clr-lut16.toPcs.perceptual.linear': _nd,
  'v4-gray-lut.toPcs.perceptual.linear': _nd,
  'v4-cmyk-mab.fromPcs.relative.linear': _mCurves,
  'srgb-v4>japancolor.relative': _mCurves,
  'japancolor>srgb-v4.perceptual': _noClip,
  'japancolor>srgb-v4.relative': _mCurves,
  'para-gamma-2.4>v2-cmyk-lut16.perceptual': _perceptual,
  'v2-rgb-matrix-trc>v4-cmyk-mab.perceptual': _mCurves,
  'v2-rgb-matrix-trc>v4-cmyk-mab.relative': _mCurves,
  'v4-cmyk-mab>srgb-v4.perceptual': _crash4d,
  'v4-cmyk-mab>srgb-v4.relative': _crash4d,
  'gamma-2.20703125>gamma-1.796875.relative': _gamma,
  'lcd-display>srgb-v4.relative': _mCurves,
  'v2-gray-trc>srgb-v4.relative': _gray,
  'srgb-v4>v4-gray-lut.perceptual': _out1,
  'v4-gray-trc>v4-gray-trc-lab.relative': _gray,
  'japancolor>v2-gray-trc-lab.relative': _gray,
  'v2-6clr-lut16>srgb-v4.perceptual': _nd,
  'v4-rgb-mab-xyz>v2-rgb-matrix-trc.perceptual': _mCurves,
  'srgb-v4>abstract>srgb-v4.relative': _mCurves,
  'link-cmyk-cmyk': _k4d,
  'srgb-v4>japancolor>link-cmyk-cmyk.relative': '$_mCurves; $_k4d',
  'v2-rgb-matrix-trc>srgb-v4>link-rgb-cmyk.relative': _mCurves,
};

void main() {
  final data = GoldenData.load();

  group('goldenError', () {
    GoldenCaseData golden(List<List<double>> outputs) => GoldenCaseData(
      id: 'shape',
      steps: const [],
      interpolation: 'tetrahedral',
      inputSpace: 'RGB ',
      outputSpace: 'RGB ',
      outputs: outputs,
    );

    test('is the largest difference for equal shapes', () {
      final e = goldenError(
        golden([
          [0, 0],
          [1, 1],
        ]),
        [
          [0, 0.25],
          [1, 1],
        ],
      );
      expect(e.error, 0.25);
      expect(e.row, 0);
    });

    test('is infinite for more or fewer values in a row', () {
      expect(
        goldenError(
          golden([
            [0, 0, 0],
          ]),
          [
            [0, 0, 0, 1],
          ],
        ).error,
        double.infinity,
      );
      expect(
        goldenError(
          golden([
            [0, 0, 0],
          ]),
          [
            [0, 0],
          ],
        ).error,
        double.infinity,
      );
    });

    test('is infinite, at row -1, for more or fewer rows', () {
      expect(
        goldenError(
          golden([
            [0],
          ]),
          [
            [0],
            [0],
          ],
        ),
        (error: double.infinity, row: -1),
      );
      expect(
        goldenError(golden([]), [
          [0],
        ]),
        (error: double.infinity, row: -1),
      );
    });
  });

  test('golden data covers every known failure', () {
    final ids = data.cases.map((c) => c.id).toSet();
    expect(_knownFailures.keys.where((id) => !ids.contains(id)), isEmpty);
  });

  group('iccDEV ${data.iccDevVersion} golden values', () {
    for (final c in data.cases) {
      test(c.id, () {
        final actual = runGoldenCase(c, data);
        final mismatch = goldenError(c, actual);
        if (mismatch.error > goldenTolerance) {
          fail(goldenMismatch(c, data, actual, mismatch));
        }
      }, skip: _knownFailures[c.id] ?? unsupportedReason(c));
    }
  });
}
