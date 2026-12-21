// Uses only the parsing library, package:icc_parser/icc_parser.dart, as a
// package user who only reads profiles would.

import 'dart:io';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

void main() {
  final srgb = ColorProfile.parse(
    File('test/resources/sRGB_v4_ICC_preference.icc').readAsBytesSync(),
  );

  test('tags can be read with the parsing library alone', () {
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

  test('the parsing library does not depend on the CMM', () {
    // The parsing library and the code it exports must not import the CMM,
    // so users who only read profiles do not get it.
    final parsing = [
      File('lib/icc_parser.dart'),
      ...Directory('lib/src')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => !f.path.startsWith('lib/src/cmm/')),
    ];
    final directive = RegExp(r"^(?:import|export) '([^']+)'", multiLine: true);
    for (final file in parsing) {
      for (final match in directive.allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        expect(uri, isNot(contains('src/cmm/')), reason: file.path);
        expect(uri, isNot(endsWith('icc_cmm.dart')), reason: file.path);
      }
    }
  });
}
