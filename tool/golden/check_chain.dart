// Compares a chain of profiles between this library and iccDEV on a dense
// grid of inputs. Use it for profiles that cannot be committed as fixtures.
//
//   dart run tool/golden/check_chain.dart --iccdev <iccDEV build directory> \
//       [--linear] [--d2b] <profile>:<intent>:<in|out> ...
//
// <intent> is 0 (perceptual) or 1 (relative colorimetric); `in` uses the
// profile from device to PCS, `out` from PCS to device. The chain gets its
// input space from the first profile.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';

Future<void> main(List<String> args) async {
  final options = args.where((a) => a.startsWith('--')).toSet();
  final iccdev = args.indexOf('--iccdev');
  final specs = <String>[];
  for (var i = 0; i < args.length; ++i) {
    if (i == iccdev || i == iccdev + 1 || args[i].startsWith('--')) continue;
    specs.add(args[i]);
  }
  if (iccdev < 0 || iccdev + 1 >= args.length || specs.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/golden/check_chain.dart --iccdev '
      '<build> [--linear] [--d2b] <profile>:<intent>:<in|out> ...',
    );
    exit(64);
  }
  final apply = '${args[iccdev + 1]}/Tools/IccApplyNamedCmm/iccApplyNamedCmm';
  final linear = options.contains('--linear');

  final steps = [
    for (final spec in specs)
      (
        path: spec.substring(0, spec.indexOf(':')),
        intent: int.parse(spec.split(':')[spec.split(':').length - 2]),
        isInput: spec.endsWith(':in'),
      ),
  ];
  final profiles = [for (final s in steps) _load(s.path)];
  final first = profiles.first.header;
  final space = _signature(
    steps.first.isInput ? first.colorSpace.value : first.pcs.value,
  );
  final inputs = _inputs(space);

  // This library.
  final cmm = ColorProfileCmm();
  final chain = cmm.buildTransformations([
    for (var i = 0; i < steps.length; ++i)
      ColorProfileTransform.create(
        profile: profiles[i],
        isInput: steps[i].isInput,
        intent: steps[i].intent == 0
            ? ColorProfileRenderingIntent.perceptual
            : ColorProfileRenderingIntent.icRelativeColorimetric,
        interpolation: linear
            ? ColorProfileInterpolation.linear
            : ColorProfileInterpolation.tetrahedral,
        lutType: ColorProfileTransformLutType.color,
        useD2BTags: options.contains('--d2b'),
      ),
  ]);
  final ours = [
    for (final row in inputs) cmm.apply(chain, Float64List.fromList(row)),
  ];

  // iccDEV.
  final temp = Directory.systemTemp.createTempSync('icc_check');
  final data = File('${temp.path}/data.txt')
    ..writeAsStringSync(
      "'$space' ; Data Format\nicEncodeFloat ; Encoding\n\n"
      '${inputs.map((r) => r.map((v) => v.toStringAsFixed(9)).join(' ')).join('\n')}\n',
    );
  final result = await Process.run(apply, [
    data.path,
    '3:9',
    if (linear) '0' else '1',
    // iccDEV uses D2Bx/B2Dx tags unless 10 is added to the intent; use them
    // in both or in neither.
    for (final s in steps) ...[
      s.path,
      '${options.contains('--d2b') ? s.intent : 10 + s.intent}',
    ],
  ]);
  temp.deleteSync(recursive: true);
  final theirs = [
    for (final line in '${result.stdout}'.split('\n'))
      if (line.contains(';') && !line.trimLeft().startsWith(';'))
        if (line.split(';').first.trim() case final v
            when v.isNotEmpty && !v.startsWith("'") && !v.startsWith('ic'))
          v.split(RegExp(r'\s+')).map(double.parse).toList(),
  ];
  if (result.exitCode != 0 || theirs.length != inputs.length) {
    stderr.writeln(
      'iccApplyNamedCmm failed (exit ${result.exitCode}):\n'
      '${result.stdout}${result.stderr}',
    );
    exit(1);
  }

  var worst = 0.0;
  var worstRow = 0;
  var sum = 0.0;
  var eightBit = 0;
  for (var r = 0; r < inputs.length; ++r) {
    // A row with more or fewer values than iccDEV's is a mismatch, as in
    // goldenError.
    var rowWorst = ours[r].length == theirs[r].length ? 0.0 : double.infinity;
    var differs = ours[r].length != theirs[r].length;
    for (var i = 0; i < theirs[r].length; ++i) {
      final a = i < ours[r].length ? ours[r][i] : double.nan;
      final d = (a - theirs[r][i]).abs();
      rowWorst = d.isNaN ? double.infinity : math.max(rowWorst, d);
      if ((a.clamp(0.0, 1.0) * 255).round() !=
          (theirs[r][i].clamp(0.0, 1.0) * 255).round()) {
        differs = true;
      }
    }
    sum += rowWorst;
    if (differs) ++eightBit;
    if (rowWorst > worst) {
      worst = rowWorst;
      worstRow = r;
    }
  }
  String fmt(List<double> row) =>
      '[${row.map((v) => v.toStringAsFixed(6)).join(', ')}]';
  stdout
    ..writeln('$space inputs: ${inputs.length}')
    ..writeln(
      'max difference: ${worst.toStringAsExponential(2)} at '
      '${fmt(inputs[worstRow])}: iccDEV ${fmt(theirs[worstRow])}, '
      'icc_parser ${fmt(ours[worstRow])}',
    )
    ..writeln(
      'mean difference: '
      '${(sum / inputs.length).toStringAsExponential(2)}',
    )
    ..writeln('rows that differ in 8 bit: $eightBit');
}

ColorProfile _load(String path) {
  final bytes = File(path).readAsBytesSync();
  return ColorProfile.fromBytes(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
  );
}

String _signature(int value) => String.fromCharCodes([
  for (var shift = 24; shift >= 0; shift -= 8) (value >> shift) & 0xFF,
]);

int _channels(String space) => switch (space) {
  'GRAY' => 1,
  'CMYK' => 4,
  'Lab ' || 'XYZ ' || 'RGB ' || 'CMY ' => 3,
  _ when space.endsWith('CLR') => int.parse(space.substring(0, 1), radix: 16),
  _ => 3,
};

List<List<double>> _inputs(String space) {
  final channels = _channels(space);
  // Dense grids for few channels; for more, as many steps per channel as
  // keep the grid within about 20000 rows, and at least 2.
  final steps = switch (channels) {
    1 => 256,
    2 => 33,
    3 => 17,
    4 => 9,
    _ => math.max(2, math.pow(20000, 1 / channels).floor()),
  };
  final rows = <List<double>>[];
  void walk(List<double> prefix) {
    if (prefix.length == channels) {
      rows.add(prefix);
      return;
    }
    for (var i = 0; i < steps; ++i) {
      walk([...prefix, i / (steps - 1)]);
    }
  }

  walk([]);
  final random = math.Random(7);
  for (var i = 0; i < 1500; ++i) {
    rows.add([for (var c = 0; c < channels; ++c) random.nextDouble()]);
  }
  if (space == 'XYZ ') {
    // Keep XYZ inside the range a PCS value can take.
    return [
      for (final r in rows) [r[0] * 0.9642, r[1], r[2] * 0.8249],
    ];
  }
  return rows;
}
