// Prints how every golden case does against this library, including the ones
// the tests skip: `dart run tool/golden/report.dart [filter]`.

import '../../test/golden/golden_harness.dart';

void main(List<String> args) {
  final data = GoldenData.load();
  final filter = args.isEmpty ? '' : args.first;
  var passed = 0;
  var failed = 0;
  var unsupported = 0;
  for (final c in data.cases.where((c) => c.id.contains(filter))) {
    final reason = unsupportedReason(c);
    if (reason != null) {
      ++unsupported;
      print('SKIP  ${c.id}: $reason');
      continue;
    }
    try {
      final actual = runGoldenCase(c, data);
      final (:error, :row) = goldenError(c, actual);
      if (error <= goldenTolerance) {
        ++passed;
        print('OK    ${c.id} (max ${error.toStringAsExponential(1)})');
      } else {
        ++failed;
        final input = data.inputs[c.inputSpace]![row];
        print(
          'FAIL  ${c.id}: ${error.toStringAsExponential(2)} at '
          '${formatRow(input)}: expected ${formatRow(c.outputs[row])}, '
          'got ${row < actual.length ? formatRow(actual[row]) : '-'}',
        );
      }
    } on Object catch (e) {
      ++failed;
      final message = '$e'.split('\n').first;
      print(
        'ERROR ${c.id}: ${e.runtimeType}: '
        '${message.length > 140 ? message.substring(0, 140) : message}',
      );
    }
  }
  print(
    '\n$passed passed, $failed failed, $unsupported unsupported '
    '(iccDEV ${data.iccDevVersion})',
  );
}
