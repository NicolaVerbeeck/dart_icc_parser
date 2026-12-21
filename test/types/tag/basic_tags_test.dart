import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:test/test.dart';

import '../../support/icc_profile_builder.dart';

ColorProfileTag _tag(Uint8List bytes) => ColorProfileTag.fromBytes(
  DataStream(
    data: ByteData.sublistView(bytes),
    length: bytes.length,
    offset: 0,
  ),
  size: bytes.length,
);

ByteWriter _header(String type) => ByteWriter()
  ..signature(type)
  ..u32(0);

void main() {
  group('Basic tag types', () {
    test('sf32', () {
      final tag = _tag(sf32Type([1.0479, 0.0229, -0.0502]));
      expect(tag, isA<ColorProfileS15Fixed16ArrayTag>());
      expect(tag.type, ColorProfileTagType.icSigS15Fixed16ArrayType);
      final values = (tag as ColorProfileS15Fixed16ArrayTag).values;
      expect(values, hasLength(3));
      expect(values[2], closeTo(-0.0502, 1e-4));
    });

    test('text', () {
      final tag = _tag(textType('Copyright someone')) as ColorProfileTextTag;
      expect(tag.type, ColorProfileTagType.icSigTextType);
      expect(tag.text, 'Copyright someone');
    });

    test('desc (v2)', () {
      final tag = _tag(
        textDescriptionType('A profile'),
      ) as ColorProfileTextDescriptionTag;
      expect(tag.type, ColorProfileTagType.icSigTextDescriptionType);
      expect(tag.text, 'A profile');
    });

    test('desc (v2) cut short after the ASCII text', () {
      final full = textDescriptionType('Short');
      final tag = _tag(
        Uint8List.sublistView(full, 0, 12 + 6),
      ) as ColorProfileTextDescriptionTag;
      expect(tag.text, 'Short');
      expect(tag.unicodeText, isNull);
    });

    test('mluc', () {
      final tag = _tag(
        mlucType([('de', 'DE', 'Ein Profil'), ('en', 'US', 'A profile')]),
      ) as ColorProfileMultiLocalizedUnicodeTag;
      expect(tag.type, ColorProfileTagType.icSigMultiLocalizedUnicodeType);
      expect(tag.texts, hasLength(2));
      expect(tag.textFor(), 'A profile');
      expect(tag.textFor(language: 'de'), 'Ein Profil');
      expect(tag.textFor(language: 'fr'), 'A profile');
    });

    test('mluc without the language asked for or English', () {
      final tag = _tag(
        mlucType([('de', 'DE', 'Ein Profil'), ('nl', 'BE', 'Een profiel')]),
      ) as ColorProfileMultiLocalizedUnicodeTag;
      expect(tag.textFor(), 'Ein Profil');
      expect(tag.textFor(language: 'nl'), 'Een profiel');
      expect(tag.textFor(language: 'nl', country: 'NL'), 'Ein Profil');
    });

    test('mluc without texts', () {
      final tag = _tag(mlucType([])) as ColorProfileMultiLocalizedUnicodeTag;
      expect(tag.texts, isEmpty);
      expect(tag.textFor(), isNull);
    });

    test('mluc with a text outside the tag is refused', () {
      final bytes = mlucType([('en', 'US', 'A profile')]);
      ByteData.sublistView(bytes).setUint32(24, 1000);
      expect(() => _tag(bytes), throwsA(isA<IccFormatException>()));
    });

    // An mluc tag whose records all point into one text of [textBytes]
    // bytes: record i at [offsetStep] * i bytes into it, in the language
    // [languages] gives it (English by default).
    Uint8List mlucSharingText(
      int records,
      int textBytes,
      int offsetStep, {
      List<String> languages = const [],
    }) {
      final w = _header('mluc')
        ..u32(records)
        ..u32(12);
      final textStart = 16 + records * 12;
      for (var i = 0; i < records; ++i) {
        final language = i < languages.length ? languages[i] : 'enUS';
        w
          ..signature(language)
          ..u32(textBytes - offsetStep * i)
          ..u32(textStart + offsetStep * i);
      }
      w.bytes(Uint8List(textBytes)..fillRange(0, textBytes, 0x41));
      return w.takeBytes();
    }

    test('mluc records that share a text decode it once', () {
      final tag = _tag(
        mlucSharingText(1000, 2000, 0),
      ) as ColorProfileMultiLocalizedUnicodeTag;
      expect(tag.texts, hasLength(1000));
      expect(tag.texts.first.text, hasLength(1000));
      expect(identical(tag.texts.first.text, tag.texts.last.text), isTrue);
    });

    test('mluc texts that end the same way are read', () {
      // 1000 and 998 bytes in a tag of 1040: the English text is the end of
      // the German one.
      final tag = _tag(
        mlucSharingText(2, 1000, 2, languages: ['deDE', 'enUS']),
      ) as ColorProfileMultiLocalizedUnicodeTag;
      expect(tag.textFor(language: 'de'), hasLength(500));
      expect(tag.textFor(), hasLength(499));
    });

    test('mluc texts that overlap past 1 MiB are refused', () {
      // Each record would decode most of the text again: 600 records of
      // 4000 bytes or less, about 2 MB from a tag of 11216 bytes.
      expect(
        () => _tag(mlucSharingText(600, 4000, 2)),
        throwsA(isA<IccFormatException>()),
      );
      // 100 such records, about 190000 bytes, are read.
      expect(
        (_tag(
          mlucSharingText(100, 2000, 2),
        ) as ColorProfileMultiLocalizedUnicodeTag).texts,
        hasLength(100),
      );
    });

    test('sig', () {
      final tag = _tag(
        (_header('sig ')..signature('CRT ')).takeBytes(),
      ) as ColorProfileSignatureTag;
      expect(tag.type, ColorProfileTagType.icSigSignatureType);
      expect(tag.signature, sig('CRT '));
    });

    test('dtim', () {
      final tag = _tag(
        (_header('dtim')
              ..u16(2026)
              ..u16(12)
              ..u16(20)
              ..u16(21)
              ..u16(30)
              ..u16(5))
            .takeBytes(),
      ) as ColorProfileDateTimeTag;
      expect(tag.type, ColorProfileTagType.icSigDateTimeType);
      expect(tag.dateTime.year, 2026);
      expect(tag.dateTime.second, 5);
    });

    test('meas', () {
      final tag = _tag(
        (_header('meas')
              ..u32(1)
              ..s15f16(0.1)
              ..s15f16(0.2)
              ..s15f16(0.3)
              ..u32(2)
              ..u16f16(0.01)
              ..u32(1))
            .takeBytes(),
      ) as ColorProfileMeasurementTag;
      expect(tag.type, ColorProfileTagType.icSigMeasurementType);
      expect(tag.observer, 1);
      expect(tag.backing.y.value, closeTo(0.2, 1e-4));
      expect(tag.geometry, 2);
      expect(tag.flare, closeTo(0.01, 1e-4));
      expect(tag.illuminant, 1);
    });

    test('view', () {
      final tag = _tag(
        (_header('view')
              ..s15f16(19.6)
              ..s15f16(20.3)
              ..s15f16(16.8)
              ..s15f16(3.9)
              ..s15f16(4.1)
              ..s15f16(3.4)
              ..u32(1))
            .takeBytes(),
      ) as ColorProfileViewingConditionsTag;
      expect(tag.type, ColorProfileTagType.icSigViewingConditionsType);
      expect(tag.illuminant.y.value, closeTo(20.3, 1e-4));
      expect(tag.surround.x.value, closeTo(3.9, 1e-4));
      expect(tag.illuminantType, 1);
    });

    test('chrm', () {
      final tag = _tag(
        (_header('chrm')
              ..u16(3)
              ..u16(1)
              ..u16f16(0.64)
              ..u16f16(0.33)
              ..u16f16(0.30)
              ..u16f16(0.60)
              ..u16f16(0.15)
              ..u16f16(0.06))
            .takeBytes(),
      ) as ColorProfileChromaticityTag;
      expect(tag.type, ColorProfileTagType.icSigChromaticityType);
      expect(tag.colorantType, 1);
      expect(tag.chromaticities, hasLength(3));
      expect(tag.chromaticities[1].$2, closeTo(0.60, 1e-4));
    });

    test('clrt', () {
      final w = _header('clrt')..u32(2);
      for (final name in ['Cyan', 'Magenta']) {
        final bytes = Uint8List(32)..setAll(0, name.codeUnits);
        w
          ..bytes(bytes)
          ..u16(30000)
          ..u16(20000)
          ..u16(10000);
      }
      final tag = _tag(w.takeBytes()) as ColorProfileColorantTableTag;
      expect(tag.type, ColorProfileTagType.icSigColorantTableType);
      expect(tag.colorants.map((c) => c.name), ['Cyan', 'Magenta']);
      expect(tag.colorants[1].pcs, [30000, 20000, 10000]);
    });
  });

  group('Basic tag parsers', () {
    test('refuse the bytes of another type', () {
      final bytes = (_header('sig ')..signature('CRT ')).takeBytes();
      expect(
        () => ColorProfileTextTag.fromBytes(
          DataStream(
            data: ByteData.sublistView(bytes),
            length: bytes.length,
            offset: 0,
          ),
          size: bytes.length,
        ),
        throwsA(isA<InvalidSignatureException>()),
      );
    });
  });

  group('Profiles', () {
    final files = [
      for (final dir in ['test/resources', 'test/resources/iccdev'])
        ...Directory(dir)
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.icc')),
    ];

    for (final file in files) {
      test('every tag of ${file.uri.pathSegments.last} parses', () {
        final bytes = file.readAsBytesSync();
        final profile = ColorProfile.fromBytes(
          DataStream(
            data: ByteData.sublistView(bytes),
            length: bytes.length,
            offset: 0,
          ),
        );
        for (final entry in profile.tagTable.tags) {
          final tag = entry.read(profile.stream);
          if (tag is ColorProfileUnknownTag) {
            // Only types this library does not parse yet may be unknown.
            expect(
              tag.type,
              isNot(
                isIn([
                  ColorProfileTagType.icSigTextType,
                  ColorProfileTagType.icSigTextDescriptionType,
                  ColorProfileTagType.icSigMultiLocalizedUnicodeType,
                  ColorProfileTagType.icSigS15Fixed16ArrayType,
                ]),
              ),
            );
          }
        }
      });
    }

    test('give their description and copyright', () {
      ColorProfile load(String path) {
        final bytes = File(path).readAsBytesSync();
        return ColorProfile.fromBytes(
          DataStream(
            data: ByteData.sublistView(bytes),
            length: bytes.length,
            offset: 0,
          ),
        );
      }

      final japan = load('test/resources/JapanColor2011Coated.icc');
      expect(japan.description, 'Japan Color 2011 Coated');
      expect(japan.copyright, contains('Copyright'));

      final srgb = load('test/resources/sRGB_v4_ICC_preference.icc');
      expect(srgb.description, contains('sRGB'));
    });
  });
}
