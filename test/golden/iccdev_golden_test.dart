// Compares this library with iccDEV, the ICC's reference implementation, on
// the golden cases in test/resources/golden/expected.json. To regenerate
// them, see tool/golden/generate.dart; `dart run tool/golden/report.dart`
// shows every case, including the skipped ones.

import 'package:test/test.dart';

import 'golden_harness.dart';

/// Cases this library does not match yet, with the expected cause. Cases
/// that need a feature this library does not have are skipped by
/// [unsupportedReason] instead.
const _knownFailures = <String, String>{};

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
      }, skip: _knownFailures[c.id] ?? unsupportedFromProfilesReason(c));
    }
  });
}
