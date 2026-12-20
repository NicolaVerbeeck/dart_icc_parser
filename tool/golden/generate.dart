// Generates the golden values in test/resources/golden/expected.json with
// iccDEV, the ICC's reference implementation
// (https://github.com/InternationalColorConsortium/iccDEV).
//
// Usage:
//   dart run tool/golden/generate.dart --iccdev <iccDEV build directory>
//
// The build directory is the CMake build of iccDEV, containing
// Tools/IccApplyNamedCmm/iccApplyNamedCmm and Tools/IccDumpProfile/
// iccDumpProfile. The script:
//   1. writes the synthetic profiles of profiles.dart to test/resources/golden,
//   2. validates them with iccDumpProfile -v and prints any warning,
//   3. runs every case of cases.dart through iccApplyNamedCmm, and
//   4. writes the results to test/resources/golden/expected.json.
//
// Values are exchanged as icEncodeFloat: device values in 0..1, Lab in the
// v4 PCS encoding (L/100, (a+128)/255, (b+128)/255) and XYZ as plain values,
// which is the encoding of the Dart API.

import 'dart:convert';
import 'dart:io';

import 'cases.dart';
import 'profiles.dart';

const _goldenDir = 'test/resources/golden';

Future<void> main(List<String> args) async {
  final index = args.indexOf('--iccdev');
  if (index < 0 || index + 1 >= args.length) {
    stderr.writeln(
      'Usage: dart run tool/golden/generate.dart '
      '--iccdev <iccDEV build directory>',
    );
    exit(64);
  }
  final build = args[index + 1];
  final apply = '$build/Tools/IccApplyNamedCmm/iccApplyNamedCmm';
  final dump = '$build/Tools/IccDumpProfile/iccDumpProfile';

  // 1 and 2: the synthetic profiles.
  for (final entry in syntheticProfiles().entries) {
    final path = '$_goldenDir/${entry.key}';
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(entry.value);
    final result = await Process.run(dump, ['-v', path]);
    final report = '${result.stdout}';
    final problems = report
        .split('\n')
        .where(
          (l) =>
              l.contains('Warning') ||
              l.contains('Error') ||
              l.contains('Critical'),
        )
        .toList();
    stdout.writeln(
      '${entry.key}: ${problems.isEmpty ? 'valid' : problems.join(' | ')}',
    );
  }

  // 3: the cases.
  final temp = Directory.systemTemp.createTempSync('icc_golden');
  var version = '';
  final cases = <Map<String, Object?>>[];
  final failed = <String>[];
  for (final c in goldenCases) {
    final data = File('${temp.path}/${c.id}.txt')
      ..writeAsStringSync(_dataFile(c.inputSpace));
    final result = await Process.run(apply, [
      data.path,
      '3:9',
      if (c.interpolation == 'linear') '0' else '1',
      for (final step in c.steps) ...[step.profile, '${step.intent}'],
    ]);
    final out = '${result.stdout}';
    final parsed = _parse(out);
    if (result.exitCode != 0 || parsed == null) {
      stdout.writeln(
        'FAILED ${c.id}: exit ${result.exitCode}\n'
        '${result.stderr}${out.split('\n').take(12).join('\n')}',
      );
      failed.add(c.id);
      continue;
    }
    if (parsed.outputs.length != goldenInputs[c.inputSpace]!.length) {
      stdout.writeln('FAILED ${c.id}: ${parsed.outputs.length} rows');
      failed.add(c.id);
      continue;
    }
    if (version.isEmpty) {
      final banner = await Process.run(apply, []);
      version =
          RegExp(r'IccProfLib version ([^\s,]+)')
              .firstMatch('${banner.stdout}${banner.stderr}')
              ?.group(1) ??
          'unknown';
    }
    cases.add({
      'id': c.id,
      'steps': [
        for (final s in c.steps)
          {'profile': s.profile, 'intent': s.intent, 'isInput': s.isInput},
      ],
      'interpolation': c.interpolation,
      'inputSpace': c.inputSpace,
      'outputSpace': parsed.space,
      'outputs': parsed.outputs,
    });
  }
  temp.deleteSync(recursive: true);

  // 4: the named colour cases, whose inputs or outputs are names.
  final named = <Map<String, Object?>>[];
  final namedTemp = Directory.systemTemp.createTempSync('icc_golden_named');
  for (final c in goldenNamedCases) {
    final data = File('${namedTemp.path}/${c.id}.txt')
      ..writeAsStringSync(
        c.inputSpace == 'nmcl'
            ? "'nmcl' ; Data Format\nicEncodeValue ; Encoding\n\n"
                  '${goldenNames.map((n) => '{ "$n" }').join('\n')}\n'
            : _dataFile(c.inputSpace),
      );
    final result = await Process.run(apply, [
      data.path,
      '3:9',
      '1',
      for (final step in c.steps) ...[step.profile, '${step.intent}'],
    ]);
    final rows = <Object>[];
    for (final line in '${result.stdout}'.split('\n')) {
      if (!line.contains(';') || line.trimLeft().startsWith(';')) continue;
      final left = line.split(';').first.trim();
      final name = RegExp(r'^\{ "(.*)" \}$').firstMatch(left);
      if (name != null) {
        rows.add(name.group(1)!);
      } else if (left.isNotEmpty &&
          !left.startsWith("'") &&
          !left.startsWith('ic')) {
        rows.add(left.split(RegExp(r'\s+')).map(double.parse).toList());
      }
    }
    final expectedRows = c.inputSpace == 'nmcl'
        ? goldenNames.length
        : goldenInputs[c.inputSpace]!.length;
    if (result.exitCode != 0 || rows.length != expectedRows) {
      stdout.writeln(
        'FAILED ${c.id}: exit ${result.exitCode}, '
        '${rows.length} rows\n${result.stdout}${result.stderr}',
      );
      failed.add(c.id);
      continue;
    }
    named.add({
      'id': c.id,
      'steps': [
        for (final s in c.steps)
          {'profile': s.profile, 'intent': s.intent, 'isInput': s.isInput},
      ],
      'inputSpace': c.inputSpace,
      'outputs': rows,
    });
  }
  namedTemp.deleteSync(recursive: true);
  if (failed.isNotEmpty) {
    // Keep the expected values as they are: a case missing from them would
    // silently not be tested.
    stderr.writeln(
      '${failed.length} cases failed, the expected values are not '
      'written: ${failed.join(', ')}',
    );
    exit(1);
  }

  // 5: the expected values.
  File('$_goldenDir/expected.json').writeAsStringSync(_json(version, cases));
  File('$_goldenDir/expected_named.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'generator': 'tool/golden/generate.dart',
      'iccDEV': version,
      'names': goldenNames,
      'cases': named,
    }),
  );
  stdout.writeln(
    'Wrote ${cases.length} of ${goldenCases.length} cases '
    '(iccDEV $version)',
  );
}

String _dataFile(String space) {
  final rows = goldenInputs[space]!
      .map((row) => row.map((v) => v.toStringAsFixed(9)).join(' '))
      .join('\n');
  return "'$space' ; Data Format\nicEncodeFloat ; Encoding\n\n$rows\n";
}

({String space, List<List<double>> outputs})? _parse(String output) {
  final lines = output.split('\n');
  final header = lines.firstWhere(
    (l) => l.contains('Data Format'),
    orElse: () => '',
  );
  final space = RegExp("'(.{4})'").firstMatch(header)?.group(1);
  if (space == null) return null;
  final outputs = <List<double>>[];
  for (final line in lines) {
    if (!line.contains(';') || line.trimLeft().startsWith(';')) continue;
    final values = line.split(';').first.trim();
    if (values.isEmpty || values.startsWith("'") || values.startsWith('ic')) {
      continue;
    }
    outputs.add(values.split(RegExp(r'\s+')).map(double.parse).toList());
  }
  return (space: space, outputs: outputs);
}

/// Writes the JSON with one row of values per line, to keep diffs readable.
String _json(String version, List<Map<String, Object?>> cases) {
  final buffer = StringBuffer()
    ..writeln('{')
    ..writeln('  "generator": "tool/golden/generate.dart",')
    ..writeln('  "iccDEV": ${jsonEncode(version)},')
    ..writeln('  "inputs": {');
  final spaces = goldenInputs.keys.toList();
  for (var i = 0; i < spaces.length; ++i) {
    buffer.writeln('    ${jsonEncode(spaces[i])}: [');
    _rows(buffer, goldenInputs[spaces[i]]!);
    buffer.writeln('    ]${i == spaces.length - 1 ? '' : ','}');
  }
  buffer
    ..writeln('  },')
    ..writeln('  "cases": [');
  for (var i = 0; i < cases.length; ++i) {
    final c = cases[i];
    buffer
      ..writeln('    {')
      ..writeln('      "id": ${jsonEncode(c['id'])},')
      ..writeln('      "steps": ${jsonEncode(c['steps'])},')
      ..writeln('      "interpolation": ${jsonEncode(c['interpolation'])},')
      ..writeln('      "inputSpace": ${jsonEncode(c['inputSpace'])},')
      ..writeln('      "outputSpace": ${jsonEncode(c['outputSpace'])},')
      ..writeln('      "outputs": [');
    _rows(buffer, c['outputs']! as List<List<double>>, indent: 8);
    buffer
      ..writeln('      ]')
      ..writeln('    }${i == cases.length - 1 ? '' : ','}');
  }
  buffer
    ..writeln('  ]')
    ..writeln('}');
  return buffer.toString();
}

void _rows(StringBuffer buffer, List<List<double>> rows, {int indent = 6}) {
  for (var i = 0; i < rows.length; ++i) {
    final row = rows[i].map((v) => _number(v)).join(', ');
    buffer.writeln('${' ' * indent}[$row]${i == rows.length - 1 ? '' : ','}');
  }
}

String _number(double v) {
  final s = v.toStringAsFixed(9);
  // Trim trailing zeros but keep one digit after the point.
  return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '.0');
}
