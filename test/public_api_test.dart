// Uses only the public library, as a package user would.

import 'dart:io';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

void main() {
  final srgb = ColorProfile.parse(
    File('test/resources/sRGB_v4_ICC_preference.icc').readAsBytesSync(),
  );

  test('tags can be read with the public library alone', () {
    final white = srgb.findTag(ICCColorProfileTag.icSigMediaWhitePointTag);
    expect(white, isA<ColorProfileXYZTag>());
    final aToB = srgb.findTag(ICCColorProfileTag.icSigAToB1Tag);
    expect(aToB, isA<ColorProfileTagLutAToB>());
    expect((aToB! as ColorProfileTagLutAToB).mCurves, hasLength(3));
  });

  test('tags can be read by signature, also ones the enum does not list', () {
    // 'rig0', the perceptual rendering intent gamut tag of v4.
    const rig0 = 0x72696730;
    expect(srgb.tagSignatures, contains(rig0));
    expect(srgb.findTagBySignature(rig0), isA<ColorProfileSignatureTag>());
    expect(srgb.findTagBySignature(0x7A7A7A7A), isNull);
  });

  test('tags are parsed once', () {
    expect(
      identical(
        srgb.findTag(ICCColorProfileTag.icSigBToA0Tag),
        srgb.findTag(ICCColorProfileTag.icSigBToA0Tag),
      ),
      isTrue,
    );
  });

  test('the tag table is public', () {
    final entry = srgb.tagTable.tags.first;
    expect(entry, isA<ColorProfileTagEntry>());
    expect(entry.read(srgb.stream), isA<ColorProfileTag>());
  });
}
