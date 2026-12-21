import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

import 'support/icc_profile_builder.dart';

ColorProfile _profile({
  required int version,
  required List<double> illuminant,
}) {
  final bytes = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: 'XYZ ',
    version: version,
    illuminant: illuminant,
  ).build();
  return ColorProfile.fromBytes(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
  );
}

/// D65, in numbers a header can hold exactly.
const _d65 = [62292 / 65536, 1.0, 71369 / 65536];

void main() {
  group('getNormIlluminantXYZ', () {
    test('is exactly D50 below version 5, whatever the header says', () {
      // iccDEV's icD50XYZ, not the s15Fixed16 numbers of a D50 header.
      for (final version in [0x02100000, 0x02400000, 0x04300000, 0x04400000]) {
        for (final illuminant in [
          d50,
          _d65,
          [0.0, 0.0, 0.0],
        ]) {
          expect(
            _profile(
              version: version,
              illuminant: illuminant,
            ).getNormIlluminantXYZ(),
            [0.9642, 1.0, 0.8249],
            reason: 'version ${version.toRadixString(16)}, $illuminant',
          );
        }
      }
    });

    test('is the header illuminant from version 5', () {
      for (final illuminant in [d50, _d65]) {
        expect(
          _profile(
            version: 0x05000000,
            illuminant: illuminant,
          ).getNormIlluminantXYZ(),
          illuminant,
        );
      }
    });
  });
}
