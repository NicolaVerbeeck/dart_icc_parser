// Uses only the CMM library, package:icc_parser/icc_cmm.dart, as a package
// user who converts colours would: it also exports the parsing library.

import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_cmm.dart';
import 'package:test/test.dart';

void main() {
  test('profiles can be read and applied with the CMM library alone', () {
    final cmyk = ColorProfile.parse(
      File('test/resources/JapanColor2011Coated.icc').readAsBytesSync(),
    );
    final rgb = ColorProfile.parse(
      File('test/resources/sRGB_v4_ICC_preference.icc').readAsBytesSync(),
    );
    final cmm = ColorProfileCmm();
    final steps = cmm.buildTransformationsFromProfiles([
      cmyk,
      rgb,
    ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
    final white = cmm.apply(steps, Float64List(4));
    expect(white, hasLength(3));
    for (final value in white) {
      expect(value, greaterThan(0.9));
    }
    expect(
      () => cmm.buildTransformationsFromProfiles([rgb, rgb, cmyk]),
      throwsA(isA<BadSpaceLinkException>()),
    );
  });
}
