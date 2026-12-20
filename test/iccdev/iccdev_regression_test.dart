// Ports of iccDEV's regression tests (.github/ci/regression in
// https://github.com/InternationalColorConsortium/iccDEV) that pin values
// this library must agree on.

import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut16.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut8.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_a_to_b.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_b_to_a.dart';
import 'package:test/test.dart';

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
  // curve-gamma-u8fixed8.cpp
  group('One-entry gamma curves keep their u8Fixed8 value', () {
    const fixtures = {
      'gamma-1.0000000000.icc': (raw: 256, gamma: 1.0),
      'gamma-1.796875.icc': (raw: 460, gamma: 1.796875),
      'gamma-2.20703125.icc': (raw: 565, gamma: 2.20703125),
      'gamma-2.3984375.icc': (raw: 614, gamma: 2.3984375),
    };
    for (final MapEntry(key: file, value: (:raw, :gamma)) in fixtures.entries) {
      test(file, () {
        final profile = _load('test/resources/iccdev/$file');
        final offsets = <int>{};
        for (final tag in [
          ICCColorProfileTag.icSigRedTRCTag,
          ICCColorProfileTag.icSigGreenTRCTag,
          ICCColorProfileTag.icSigBlueTRCTag,
        ]) {
          final curve = profile.findTag(tag)! as ColorProfileTagCurve;
          expect(curve.curve, hasLength(1), reason: '$tag holds a gamma');
          expect((curve.curve[0] * 65535).round(), raw, reason: '$tag');
          expect(curve.curve[0] * 65535 / 256, closeTo(gamma, 1e-12));
          offsets.add(
            profile.tagTable.tags
                .firstWhere((t) => t.signature.value == tag.code)
                .offset
                .value,
          );
        }
        // The three TRC tags share one curve.
        expect(offsets, hasLength(1));
      });
    }
  });

  // lab-to-xyz-noclip.cpp
  group('Lab to XYZ follows the CIE linear segment without clipping', () {
    test('the inverse cube root stays linear below the knee', () {
      expect(
        ColorProfilePCSUtils.icICubeth(0),
        closeTo(-(16 / 116) / 7.787037037037037, 1e-12),
      );
    });

    test('L* 0 with b* 50 gives a negative Z and converts back', () {
      final lab = Float64List.fromList([0, 0, 50]);
      final xyz = Float64List(3);
      ColorProfilePCSUtils.icLabToXYZ(xyz, lab: lab);
      expect(xyz[2], lessThan(0));

      final back = Float64List(3);
      ColorProfilePCSUtils.icXYZtoLab(back, xyz: xyz);
      for (var i = 0; i < 3; ++i) {
        expect(back[i], closeTo(lab[i], 1e-9));
      }
    });
  });

  // v2-legacy-pcs.cpp, groups 1 and 2.
  group('v2 legacy PCS encoding', () {
    test('only lut16 uses the legacy encoding', () {
      final lut16 = _load('test/resources/iccdev/v2CmykLut16.icc')
          .findTag(ICCColorProfileTag.icSigAToB0Tag);
      final lut8 = _load('test/resources/iccdev/v2RgbLut8.icc')
          .findTag(ICCColorProfileTag.icSigAToB0Tag);
      final srgb = _load('test/resources/sRGB_v4_ICC_preference.icc');
      final aToB = srgb.findTag(ICCColorProfileTag.icSigAToB0Tag);
      final bToA = srgb.findTag(ICCColorProfileTag.icSigBToA0Tag);

      expect(lut16, isA<ColorProfileTagLut16>());
      expect((lut16! as ColorProfileTagLut16).useLegacyPCS, isTrue);
      expect(lut8, isA<ColorProfileTagLut8>());
      expect((lut8! as ColorProfileTagLut8).useLegacyPCS, isFalse);
      expect(aToB, isA<ColorProfileTagLutAToB>());
      expect((aToB! as ColorProfileTagLutAToB).useLegacyPCS, isFalse);
      expect(bToA, isA<ColorProfileTagLutBToA>());
      expect((bToA! as ColorProfileTagLutBToA).useLegacyPCS, isFalse);
    });

    test('v2 to v4 Lab scales by exactly 65535/65280 and back', () {
      const factor = 65535.0 / 65280.0;
      for (final probe in const [
        [0.0, 0.5, 0.5],
        [1.0, 0.5, 0.5],
        [0.5, 0.0, 1.0],
        [0.25, 0.75, 0.125],
      ]) {
        final lab4 = Float64List(3);
        ColorProfilePCSUtils.lab2ToLab4(
          source: Float64List.fromList(probe),
          dest: lab4,
          noClip: true,
        );
        final back = Float64List(3);
        ColorProfilePCSUtils.lab4ToLab2(source: lab4, dest: back);
        for (var i = 0; i < 3; ++i) {
          expect(lab4[i], closeTo(probe[i] * factor, 1e-12));
          expect(back[i], closeTo(probe[i], 1e-12));
        }
      }
    });
  });
}
