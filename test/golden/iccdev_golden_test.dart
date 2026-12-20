// Compares this library with iccDEV, the ICC's reference implementation, on
// the golden cases in test/resources/golden/expected.json. To regenerate
// them, see tool/golden/generate.dart; `dart run tool/golden/report.dart`
// shows every case, including the skipped ones.

import 'package:test/test.dart';

import 'golden_harness.dart';

const _gray = 'gray (monochrome TRC) profiles are not supported';
const _nd = 'LUTs with 1, 2 or 5 and more inputs are not supported';

/// Cases this library does not match yet, with the expected cause. Each fix
/// removes its entries.
const _knownFailures = <String, String>{
  'v2-gray-trc.toPcs.perceptual': _gray,
  'v2-gray-trc.toPcs.relative': _gray,
  'v2-gray-trc-lab.toPcs.perceptual': _gray,
  'v2-gray-trc-lab.toPcs.relative': _gray,
  'v4-gray-lut.toPcs.perceptual': _nd,
  'v4-gray-lut.toPcs.relative': _nd,
  'v4-gray-trc.toPcs.relative': _gray,
  'v4-gray-trc-lab.toPcs.relative': _gray,
  'v2-6clr-lut16.toPcs.perceptual': _nd,
  'v2-6clr-lut16.toPcs.relative': _nd,
  'v2-gray-trc.fromPcs.relative': _gray,
  'v2-gray-trc-lab.fromPcs.relative': _gray,
  'v4-gray-trc.fromPcs.relative': _gray,
  'v4-gray-trc-lab.fromPcs.relative': _gray,
  'v2-6clr-lut16.toPcs.perceptual.linear': _nd,
  'v4-gray-lut.toPcs.perceptual.linear': _nd,
  'v2-gray-trc>srgb-v4.relative': _gray,
  'v4-gray-trc>v4-gray-trc-lab.relative': _gray,
  'japancolor>v2-gray-trc-lab.relative': _gray,
  'v2-6clr-lut16>srgb-v4.perceptual': _nd,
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

  group('iccDEV golden values, directions worked out from the profiles', () {
    for (final c in data.cases) {
      test(c.id, () {
        final actual = runGoldenCaseFromProfiles(c, data);
        final (:error, :row) = goldenError(c, actual);
        expect(
          error,
          lessThanOrEqualTo(goldenTolerance),
          reason: 'Worst at input row $row',
        );
      }, skip: _knownFailures[c.id] ?? unsupportedReason(c));
    }
  });
}
