import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/types/tag/named/color_profile_tag_named_color2.dart';
import 'package:test/test.dart';

import '../support/icc_profile_builder.dart';

DataStream _stream(Uint8List bytes) => DataStream(
  data: ByteData.sublistView(bytes),
  length: bytes.length,
  offset: 0,
);

ColorProfile _parse(Uint8List bytes) => ColorProfile.fromBytes(_stream(bytes));

/// XYZ as namedColor2Type stores it: u1Fixed15, 1.0 is 32768.
List<int> _xyz(double x, double y, double z) => [
  for (final v in [x, y, z]) (v * 32768).round(),
];

/// A named colour profile with the given PCS and ncl2 tag.
ColorProfile _named(String pcs, Uint8List ncl2) => _parse(
  (IccProfileBuilder(deviceClass: 'nmcl', colorSpace: 'RGB ', pcs: pcs)
        ..add('wtpt', xyzType([d50]))
        ..add('ncl2', ncl2))
      .build(),
);

void main() {
  group('Named colours with an XYZ PCS', () {
    final named = ColorProfileNamedColors.fromProfile(
      _named(
        'XYZ ',
        namedColor2Type(
          [
            ('White', _xyz(0.9642, 1, 0.8249), [65535, 65535, 65535]),
            ('Mid', _xyz(0.2, 0.18, 0.12), [30000, 28000, 26000]),
            ('Red', _xyz(0.4361, 0.2225, 0.0139), [65535, 0, 0]),
            ('Black', [0, 0, 0], [0, 0, 0]),
          ],
          prefix: 'P ',
          suffix: ' S',
        ),
      ),
    );

    test('have the prefix and the suffix in their names', () {
      expect(named.colors.map((c) => c.name), [
        'P White S',
        'P Mid S',
        'P Red S',
        'P Black S',
      ]);
      expect(named.pcs, ColorSpaceSignature.icSigXYZData);
      expect(named.deviceSpace, ColorSpaceSignature.icSigRgbData);
    });

    test('give plain XYZ, with the D50 white at Y = 1', () {
      final white = named['P White S']!;
      expect(white.pcs[0], closeTo(0.9642, 1e-4));
      expect(white.pcs[1], closeTo(1, 1e-4));
      expect(white.pcs[2], closeTo(0.8249, 1e-4));
      expect(white.device, [1, 1, 1]);
      final mid = named['P Mid S']!;
      expect(mid.pcs[0], closeTo(0.2, 1e-4));
      expect(mid.pcs[1], closeTo(0.18, 1e-4));
      expect(mid.pcs[2], closeTo(0.12, 1e-4));
    });

    test('give CIELAB', () {
      final white = named['P White S']!.lab;
      expect(white[0], closeTo(100, 1e-2));
      expect(white[1], closeTo(0, 1e-2));
      expect(white[2], closeTo(0, 1e-2));
      // Y = 0.18 is L* 49.5.
      expect(named['P Mid S']!.lab[0], closeTo(49.5, 1e-1));
      expect(named['P Black S']!.lab, [0, 0, 0]);
    });

    test('give their value in either PCS', () {
      final white = named['P White S']!;
      expect(
        white.pcsIn(ColorSpaceSignature.icSigXYZData)[1],
        closeTo(1, 1e-9),
      );
      final lab = white.pcsIn(ColorSpaceSignature.icSigLabData);
      expect(lab[0], closeTo(1, 1e-4));
      expect(lab[1], closeTo(128 / 255, 1e-4));
      expect(lab[2], closeTo(128 / 255, 1e-4));
      final mid = named['P Mid S']!;
      final xyz = mid.pcsIn(ColorSpaceSignature.icSigXYZData);
      for (var i = 0; i < 3; ++i) {
        expect(xyz[i], closeTo(mid.pcs[i], 1e-9));
      }
      expect(
        () => mid.pcsIn(ColorSpaceSignature.icSigRgbData),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('find the colour nearest to a Lab value', () {
      // L* 50 is nearest to the mid gray, L* 97 to the white.
      expect(
        named.nearest([
          0.5,
          128 / 255,
          128 / 255,
        ], space: ColorSpaceSignature.icSigLabData).name,
        'P Mid S',
      );
      expect(
        named.nearest([
          0.97,
          128 / 255,
          128 / 255,
        ], space: ColorSpaceSignature.icSigLabData).name,
        'P White S',
      );
      expect(
        () => named.nearest([
          0.5,
          0.5,
          0.5,
        ], space: ColorSpaceSignature.icSigRgbData),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('find the colour nearest to an XYZ value', () {
      expect(named.nearest([0.9, 0.95, 0.8]).name, 'P White S');
      expect(named.nearest([0.19, 0.18, 0.13]).name, 'P Mid S');
      expect(named.nearest([0.4, 0.2, 0.02]).name, 'P Red S');
      expect(named.nearest([0.01, 0.01, 0.01]).name, 'P Black S');
    });
  });

  group('Named colour profiles', () {
    test('need a Lab or XYZ PCS', () {
      expect(
        () => ColorProfileNamedColors.fromProfile(
          _named('RGB ', namedColor2Type([])),
        ),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('without colours have no nearest colour', () {
      final named = ColorProfileNamedColors.fromProfile(
        _named('Lab ', namedColor2Type([])),
      );
      expect(named.colors, isEmpty);
      expect(() => named.nearest([0.5, 0.5, 0.5]), throwsStateError);
    });
  });

  group('namedColor2Type', () {
    test('is parsed with its flags, names and values', () {
      final tag = ColorProfileTagNamedColor2.fromBytes(
        _stream(
          namedColor2Type(
            [
              ('One', [1, 2, 3], [4, 5]),
              ('Two', [6, 7, 8], [9, 10]),
            ],
            prefix: 'a',
            suffix: 'b',
            vendorFlags: 0x10000,
          ),
        ),
      );
      expect(tag.type, ColorProfileTagType.icSigNamedColor2Type);
      expect(tag.vendorFlags, 0x10000);
      expect(tag.prefix, 'a');
      expect(tag.suffix, 'b');
      expect(tag.deviceCoordinateCount, 2);
      expect(tag.entries.map((e) => e.rootName), ['One', 'Two']);
      expect(tag.entries[1].pcs, [6, 7, 8]);
      expect(tag.entries[1].device, [9, 10]);
    });

    test('rejects another type signature', () {
      expect(
        () => ColorProfileTagNamedColor2.fromBytes(_stream(curvGammaType(2.2))),
        throwsA(isA<InvalidSignatureException>()),
      );
    });

    test('rejects more than 15 device values', () {
      expect(
        () => ColorProfileTagNamedColor2.fromBytes(
          _stream(namedColor2Type([], deviceCount: 16)),
        ),
        throwsA(isA<IccFormatException>()),
      );
    });

    test('rejects a colour count its data cannot hold', () {
      final bytes = namedColor2Type([
        ('One', [1, 2, 3], []),
      ]);
      ByteData.sublistView(bytes).setUint32(12, 0x7FFFFFFF);
      expect(
        () => ColorProfileTagNamedColor2.fromBytes(_stream(bytes)),
        throwsA(isA<IccFormatException>()),
      );
    });
  });
}
