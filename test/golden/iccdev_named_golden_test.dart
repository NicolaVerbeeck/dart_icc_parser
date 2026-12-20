// Compares the named colour lookups with iccDEV, on the cases of
// test/resources/golden/expected_named.json (see tool/golden/generate.dart).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

import 'golden_harness.dart';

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

void main() {
  final json = jsonDecode(
    File('test/resources/golden/expected_named.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final cases = {
    for (final c
        in (json['cases']! as List<Object?>).cast<Map<String, Object?>>())
      c['id']! as String: c['outputs']! as List<Object?>,
  };
  final names = (json['names']! as List<Object?>).cast<String>();
  final inputs = GoldenData.load().inputs;
  final named = ColorProfileNamedColors.fromProfile(
    _load('test/resources/iccdev/cmm-namedcolor-v4.icc'),
  );
  final srgb = _load('test/resources/sRGB_v4_ICC_preference.icc');
  final cmm = ColorProfileCmm();

  void expectRow(Object? expected, List<double> actual, String reason) {
    final row = (expected! as List<Object?>).cast<num>();
    for (var i = 0; i < row.length; ++i) {
      expect(actual[i], closeTo(row[i], goldenTolerance), reason: reason);
    }
  }

  group('iccDEV ${json['iccDEV']} named colours', () {
    test('names to PCS', () {
      final expected = cases['named>pcs']!;
      for (var i = 0; i < names.length; ++i) {
        expectRow(expected[i], named[names[i]]!.pcs, names[i]);
      }
    });

    test('names to sRGB', () {
      final expected = cases['named>srgb-v4.relative']!;
      final steps = cmm.buildTransformationsFromProfiles(
        [srgb],
        intent: ColorProfileRenderingIntent.icRelativeColorimetric,
        sourceIsPcs: true,
      );
      for (var i = 0; i < names.length; ++i) {
        expectRow(
          expected[i],
          cmm.apply(steps, named[names[i]]!.pcs),
          names[i],
        );
      }
    });

    test('Lab to the nearest name', () {
      final expected = cases['pcs>named']!;
      final labs = inputs['Lab ']!;
      for (var i = 0; i < labs.length; ++i) {
        expect(named.nearest(labs[i]).name, expected[i], reason: '${labs[i]}');
      }
    });

    test('sRGB to the nearest name', () {
      final expected = cases['srgb-v4>named.relative']!;
      final steps = cmm.buildTransformationsFromProfiles([
        srgb,
      ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
      final rgbs = inputs['RGB ']!;
      for (var i = 0; i < rgbs.length; ++i) {
        final pcs = cmm.apply(steps, Float64List.fromList(rgbs[i]));
        expect(named.nearest(pcs).name, expected[i], reason: '${rgbs[i]}');
      }
    });
  });

  group('Named colours', () {
    test('give their device values', () {
      final red = named['Red']!;
      expect(red.device, hasLength(4));
      expect(red.device[1], closeTo(1, 1e-4));
      expect(red.lab[0], closeTo(46, 1e-2));
    });

    test('return null for a name that is not in the profile', () {
      expect(named['Not a colour'], isNull);
    });

    test('need a named colour tag', () {
      expect(
        () => ColorProfileNamedColors.fromProfile(srgb),
        throwsA(isA<MissingTagException>()),
      );
    });
  });
}
