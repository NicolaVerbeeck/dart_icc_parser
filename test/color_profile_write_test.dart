import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:icc_parser/src/utils/md5.dart';
import 'package:test/test.dart';

ColorProfile _parse(Uint8List bytes) => ColorProfile.fromBytes(
  DataStream(
    data: ByteData.sublistView(bytes),
    length: bytes.length,
    offset: 0,
  ),
);

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('MD5', () {
    // RFC 1321, appendix A.5.
    const vectors = {
      '': 'd41d8cd98f00b204e9800998ecf8427e',
      'a': '0cc175b9c0f1b6a831c399e269772661',
      'abc': '900150983cd24fb0d6963f7d28e17f72',
      'message digest': 'f96b697d7cb7938d525a2f31aaf161d0',
      'abcdefghijklmnopqrstuvwxyz': 'c3fcd3d76192e4007dfb496cca67e13b',
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789':
          'd174ab98d277d9f5a5611c2c9f419d9f',
      '1234567890123456789012345678901234567890'
              '1234567890123456789012345678901234567890':
          '57edf4a22be3c955ac49da2e2107b67a',
    };
    for (final MapEntry(key: input, value: digest) in vectors.entries) {
      test('"$input"', () => expect(_hex(md5(ascii.encode(input))), digest));
    }
  });

  group('Profile ID', () {
    for (final path in [
      'test/resources/sRGB_v4_ICC_preference.icc',
      'test/resources/iccdev/cmm-namedcolor-v4.icc',
    ]) {
      test('matches the stored ID of $path', () {
        expect(_parse(File(path).readAsBytesSync()).hasValidProfileId, isTrue);
      });
    }

    test('does not match after a change', () {
      final bytes = File('test/resources/sRGB_v4_ICC_preference.icc')
          .readAsBytesSync();
      bytes[bytes.length - 10] ^= 0xFF;
      expect(_parse(bytes).hasValidProfileId, isFalse);
    });

    test('is null for a profile without one', () {
      final bytes = File('test/resources/JapanColor2011Coated.icc')
          .readAsBytesSync();
      expect(_parse(bytes).hasValidProfileId, isNull);
    });
  });

  group('write', () {
    for (final path in [
      'test/resources/sRGB_v4_ICC_preference.icc',
      'test/resources/JapanColor2011Coated.icc',
      'test/resources/iccdev/gamma-2.20703125.icc',
      'test/resources/iccdev/v2CmykLut16.icc',
      'test/resources/golden/v4-cmyk-mab.icc',
    ]) {
      test('round trips $path', () {
        final original = _parse(File(path).readAsBytesSync());
        final written = original.write();
        final copy = _parse(written);

        expect(written.length % 4, 0);
        expect(ByteData.sublistView(written).getUint32(0), written.length);
        expect(copy.tagTable.length, original.tagTable.length);
        for (final entry in copy.tagTable.tags) {
          expect(entry.offset.value % 4, 0);
          expect(
            entry.read(copy.stream).runtimeType,
            original.findTag(entry.knownTag!)!.runtimeType,
          );
        }
        if (!original.isVersion2) {
          expect(copy.hasValidProfileId, isTrue);
        }

        // The written profile converts exactly like the original.
        final cmm = ColorProfileCmm();
        final channels = original.header.resolvedColorSpace.numSamples;
        for (final profile in [original, copy]) {
          expect(
            cmm.apply(
              cmm.buildTransformationsFromProfiles([profile]),
              Float64List(channels)..fillRange(0, channels, 0.3),
            ),
            cmm.apply(
              cmm.buildTransformationsFromProfiles([original]),
              Float64List(channels)..fillRange(0, channels, 0.3),
            ),
          );
        }
      });
    }

    test('writes shared tag data once', () {
      // The red, green and blue TRC tags share one curve.
      final original = _parse(
        File('test/resources/iccdev/gamma-2.20703125.icc').readAsBytesSync(),
      );
      final copy = _parse(original.write());
      final offsets = {
        for (final entry in copy.tagTable.tags)
          if (const [
            'rTRC',
            'gTRC',
            'bTRC',
          ].any((s) => entry.signature.value == _sig(s)))
            entry.offset.value,
      };
      expect(offsets, hasLength(1));
    });
  });
}

int _sig(String s) => s.codeUnits.fold(0, (v, c) => (v << 8) | c);
