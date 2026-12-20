import 'dart:math';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

/// sRGB colorants adapted to D50, as stored in the sRGB IEC61966-2.1 profile.
const _red = [0.4361, 0.2225, 0.0139];
const _green = [0.3851, 0.7169, 0.0971];
const _blue = [0.1431, 0.0606, 0.7141];

void main() {
  for (final parametric in [true, false]) {
    final curveKind = parametric ? 'parametric' : 'sampled';

    group('sRGB matrix/TRC profile with $curveKind curves', () {
      final profile = _parse(
        _buildSrgbMatrixTrcProfile(parametric: parametric),
      );
      final cmm = ColorProfileCmm();
      final toPcs = cmm.buildTransformations([_transform(profile, true)]);
      final fromPcs = cmm.buildTransformations([_transform(profile, false)]);

      test('converts device RGB to the XYZ of the sRGB formula', () {
        for (final rgb in [
          [0.25, 0.25, 0.25],
          [0.5, 0.5, 0.5],
          [0.75, 0.75, 0.75],
          [1.0, 0.0, 0.0],
          [0.2, 0.6, 0.9],
          [0.02, 0.5, 0.98],
        ]) {
          final xyz = _decode(cmm.apply(toPcs, Float64List.fromList(rgb)));
          final expected = _srgbToXyz(rgb);
          for (var i = 0; i < 3; ++i) {
            expect(xyz[i], closeTo(expected[i], 2e-4), reason: '$rgb[$i]');
          }
        }
      });

      test('gives the Y of IEC 61966-2-1 for grays', () {
        // The colorants' Y add up to 1: Y is the linear value of the formula.
        for (final (gray, y) in [
          (0.25, 0.0509),
          (0.5, 0.2140),
          (0.75, 0.5225),
        ]) {
          final xyz = _decode(
            cmm.apply(toPcs, Float64List.fromList([gray, gray, gray])),
          );
          expect(xyz[1], closeTo(y, 1e-3), reason: '$gray');
        }
      });

      test('round trips through both directions', () {
        for (final rgb in [
          [0.25, 0.25, 0.25],
          [0.5, 0.5, 0.5],
          [0.75, 0.75, 0.75],
          [0.2, 0.6, 0.9],
          [0.9, 0.1, 0.4],
          [0.02, 0.5, 0.98],
        ]) {
          final back = cmm.apply(
            fromPcs,
            cmm.apply(toPcs, Float64List.fromList(rgb)),
          );
          for (var i = 0; i < 3; ++i) {
            expect(back[i], closeTo(rgb[i], 1e-3), reason: '$rgb[$i]');
          }
        }
      });

      test('converts the XYZ of the sRGB formula back to device RGB', () {
        final xyz = _srgbToXyz([0.5, 0.5, 0.5]);
        final rgb = cmm.apply(fromPcs, _encode(xyz));
        for (var i = 0; i < 3; ++i) {
          expect(rgb[i], closeTo(0.5, 1e-3));
        }
      });
    });
  }
}

ColorProfileTransform _transform(ColorProfile profile, bool isInput) =>
    ColorProfileTransform.create(
      profile: profile,
      isInput: isInput,
      intent: ColorProfileRenderingIntent.icRelativeColorimetric,
      interpolation: ColorProfileInterpolation.tetrahedral,
      lutType: ColorProfileTransformLutType.color,
      useD2BTags: false,
    );

ColorProfile _parse(Uint8List bytes) => ColorProfile.fromBytes(
  DataStream(
    data: ByteData.sublistView(bytes),
    length: bytes.length,
    offset: 0,
  ),
);

/// The PCS XYZ is encoded: the value 1.0 is stored as 32768 / 65535.
Float64List _decode(Float64List pcs) =>
    Float64List.fromList(pcs.map((v) => v * 65535 / 32768).toList());

Float64List _encode(List<double> xyz) =>
    Float64List.fromList(xyz.map((v) => v * 32768 / 65535).toList());

double _srgbToLinear(double v) =>
    v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();

List<double> _srgbToXyz(List<double> rgb) {
  final r = _srgbToLinear(rgb[0]);
  final g = _srgbToLinear(rgb[1]);
  final b = _srgbToLinear(rgb[2]);
  return [
    for (var i = 0; i < 3; ++i) _red[i] * r + _green[i] * g + _blue[i] * b,
  ];
}

/// Builds a minimal version 4 display profile with the sRGB colorants and
/// tone curves as matrix/TRC tags. The tone curves are a parametric curve
/// when [parametric] is true and a sampled curve of 1024 entries otherwise.
Uint8List _buildSrgbMatrixTrcProfile({required bool parametric}) {
  int sig(String s) => s.codeUnits.fold(0, (value, c) => (value << 8) | c);

  Uint8List xyzType(List<double> xyz) {
    final data = ByteData(20)..setUint32(0, sig('XYZ '));
    for (var i = 0; i < 3; ++i) {
      data.setInt32(8 + i * 4, (xyz[i] * 65536).round());
    }
    return data.buffer.asUint8List();
  }

  Uint8List curveType() {
    if (parametric) {
      const params = [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045];
      final data = ByteData(12 + params.length * 4)
        ..setUint32(0, sig('para'))
        ..setUint16(8, 3);
      for (var i = 0; i < params.length; ++i) {
        data.setInt32(12 + i * 4, (params[i] * 65536).round());
      }
      return data.buffer.asUint8List();
    }
    const entries = 1024;
    final data = ByteData(12 + entries * 2)
      ..setUint32(0, sig('curv'))
      ..setUint32(8, entries);
    for (var i = 0; i < entries; ++i) {
      final linear = _srgbToLinear(i / (entries - 1));
      data.setUint16(12 + i * 2, (linear * 65535).round());
    }
    return data.buffer.asUint8List();
  }

  final trc = curveType();
  final elements = <(String, Uint8List)>[
    ('wtpt', xyzType(const [0.9642, 1.0, 0.8249])),
    ('rXYZ', xyzType(_red)),
    ('gXYZ', xyzType(_green)),
    ('bXYZ', xyzType(_blue)),
    ('rTRC', trc),
    ('gTRC', trc),
    ('bTRC', trc),
  ];

  var offset = 128 + 4 + elements.length * 12;
  final tagOffsets = <int>[];
  for (final (_, bytes) in elements) {
    tagOffsets.add(offset);
    offset += (bytes.length + 3) & ~3;
  }
  final size = offset;

  final data = ByteData(size)
    ..setUint32(0, size)
    ..setUint32(8, 0x04300000) // Version 4.3
    ..setUint32(12, sig('mntr'))
    ..setUint32(16, sig('RGB '))
    ..setUint32(20, sig('XYZ '))
    ..setUint32(36, sig('acsp'))
    ..setInt32(68, (0.9642 * 65536).round()) // D50 illuminant
    ..setInt32(72, 65536)
    ..setInt32(76, (0.8249 * 65536).round())
    ..setUint32(128, elements.length);
  final bytes = data.buffer.asUint8List();
  for (var i = 0; i < elements.length; ++i) {
    final (signature, element) = elements[i];
    data
      ..setUint32(132 + i * 12, sig(signature))
      ..setUint32(136 + i * 12, tagOffsets[i])
      ..setUint32(140 + i * 12, element.length);
    bytes.setAll(tagOffsets[i], element);
  }
  return bytes;
}
