import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs_encoding.dart';
import 'package:test/test.dart';

import '../support/icc_profile_builder.dart';

ColorProfile _parse(Uint8List bytes) => ColorProfile.fromBytes(
  DataStream(
    data: ByteData.sublistView(bytes),
    length: bytes.length,
    offset: 0,
  ),
);

ColorProfile _load(String path) => _parse(File(path).readAsBytesSync());

ColorProfileTransform _create(ColorProfile profile, {required bool isInput}) =>
    ColorProfileTransform.create(
      profile: profile,
      isInput: isInput,
      intent: ColorProfileRenderingIntent.icRelativeColorimetric,
      interpolation: ColorProfileInterpolation.tetrahedral,
      lutType: ColorProfileTransformLutType.color,
      useD2BTags: false,
    );

/// A colour space profile whose data are device Lab values: Lab to Lab and
/// back through identity LUTs.
ColorProfile _labSpace() {
  final identity = [curvIdentityType(), curvIdentityType(), curvIdentityType()];
  return _parse(
    (IccProfileBuilder(deviceClass: 'spac', colorSpace: 'Lab ', pcs: 'Lab ')
          ..add('wtpt', xyzType([d50]))
          ..add(
            'A2B0',
            lutAToBType(inputChannels: 3, outputChannels: 3, bCurves: identity),
          )
          ..add(
            'B2A0',
            lutBToAType(inputChannels: 3, outputChannels: 3, bCurves: identity),
          ))
        .build(),
  );
}

void main() {
  final srgb = _load('test/resources/sRGB_v4_ICC_preference.icc');
  final japan = _load('test/resources/JapanColor2011Coated.icc');
  final matrixTrc = _load('test/resources/iccdev/para-gamma-2.4.icc');
  final link = _load('test/resources/golden/v4-link-cmyk-cmyk.icc');
  final abstract = _load('test/resources/golden/v4-abstract-lab.icc');
  final cmm = ColorProfileCmm();

  group('PCS values at the ends of a chain', () {
    test('XYZ comes out plain: D50 white has Y = 1', () {
      final steps = cmm.buildTransformations([
        _create(matrixTrc, isInput: true),
      ]);
      final white = cmm.apply(steps, Float64List.fromList([1, 1, 1]));
      expect(white[0], closeTo(0.9642, 1e-3));
      expect(white[1], closeTo(1.0, 1e-3));
      expect(white[2], closeTo(0.8249, 1e-3));
    });

    test('The encoding steps go from XYZ to XYZ', () {
      for (final isInput in [true, false]) {
        final steps = cmm.buildTransformations([
          _create(matrixTrc, isInput: isInput),
        ]);
        expect(steps, hasLength(2));
        // After an input transform, before an output transform.
        final encoding = (isInput ? steps.last : steps.first).transform;
        expect(encoding, isA<ColorProfilePcsEncodingTransform>());
        expect(
          encoding.getSourceColorSpace(),
          ColorSpaceSignature.icSigXYZData,
        );
        expect(
          encoding.getDestinationColorSpace(),
          ColorSpaceSignature.icSigXYZData,
        );
      }
    });

    test('XYZ goes in plain', () {
      final steps = cmm.buildTransformations([
        _create(matrixTrc, isInput: false),
      ]);
      final rgb = cmm.apply(steps, Float64List.fromList([0.9642, 1, 0.8249]));
      for (final v in rgb) {
        expect(v, closeTo(1, 1e-3));
      }
    });

    test('Lab from a lut16 profile comes out in the v4 encoding', () {
      // JapanColor's A2B1 is a lut16, which holds Lab in the v2 encoding.
      final steps = cmm.buildTransformations([_create(japan, isInput: true)]);
      final white = cmm.apply(steps, Float64List.fromList([0, 0, 0, 0]));
      expect(white[0], greaterThan(0.95));
      expect(white[1], closeTo(128 / 255, 0.02));
      expect(white[2], closeTo(128 / 255, 0.03));
    });
  });

  group('Connecting transforms', () {
    test('two input profiles in a row do not connect', () {
      expect(
        () => cmm.buildTransformations([
          _create(srgb, isInput: true),
          _create(japan, isInput: true),
        ]),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('different device spaces do not connect', () {
      expect(
        () => cmm.buildTransformations([
          _create(srgb, isInput: true),
          _create(srgb, isInput: false),
          _create(link, isInput: true),
        ]),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('a device link cannot be used from the PCS', () {
      expect(
        () => _create(link, isInput: false),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('an abstract profile is used from PCS to PCS either way', () {
      final asInput = _create(abstract, isInput: true);
      final asOutput = _create(abstract, isInput: false);
      expect(asOutput.isInput, isTrue);
      final lab = Float64List.fromList([0.5, 0.6, 0.4]);
      expect(
        cmm.apply(cmm.buildTransformations([asOutput]), lab),
        cmm.apply(cmm.buildTransformations([asInput]), lab),
      );
    });

    group('an abstract profile whose spaces are not Lab or XYZ', () {
      ColorProfile abstractProfile({
        required String colorSpace,
        required String pcs,
      }) {
        final identity = [
          curvIdentityType(),
          curvIdentityType(),
          curvIdentityType(),
        ];
        return _parse(
          (IccProfileBuilder(
                  deviceClass: 'abst',
                  colorSpace: colorSpace,
                  pcs: pcs,
                )
                ..add('wtpt', xyzType([d50]))
                ..add(
                  'A2B0',
                  lutAToBType(
                    inputChannels: 3,
                    outputChannels: 3,
                    bCurves: identity,
                  ),
                ))
              .build(),
        );
      }

      test('is refused when its data colour space is CMYK', () {
        // A CMYK profile with an A2B0 tag, its class set to abstract.
        final bytes = File(
          'test/resources/JapanColor2011Coated.icc',
        ).readAsBytesSync()..setRange(12, 16, 'abst'.codeUnits);
        final profile = _parse(bytes);
        for (final isInput in [true, false]) {
          expect(
            () => _create(profile, isInput: isInput),
            throwsA(isA<BadSpaceLinkException>()),
          );
        }
        expect(
          () => cmm.buildTransformationsFromProfiles([srgb, profile, srgb]),
          throwsA(isA<BadSpaceLinkException>()),
        );
      });

      test('is refused when its data colour space is RGB', () {
        final profile = abstractProfile(colorSpace: 'RGB ', pcs: 'Lab ');
        expect(
          () => _create(profile, isInput: true),
          throwsA(isA<BadSpaceLinkException>()),
        );
      });

      test('is refused when its PCS is RGB', () {
        final profile = abstractProfile(colorSpace: 'Lab ', pcs: 'RGB ');
        expect(
          () => _create(profile, isInput: true),
          throwsA(isA<BadSpaceLinkException>()),
        );
      });

      test('is accepted with Lab or XYZ in both places', () {
        for (final colorSpace in ['Lab ', 'XYZ ']) {
          for (final pcs in ['Lab ', 'XYZ ']) {
            final transform = _create(
              abstractProfile(colorSpace: colorSpace, pcs: pcs),
              isInput: false,
            );
            expect(transform.pcsAtSource, isTrue);
            expect(transform.pcsAtDestination, isTrue);
          }
        }
      });
    });

    test('device Lab values pass between two colour space profiles', () {
      // Lab space profile used from the PCS, then to it: the Lab values in
      // between are device values, not PCS values.
      final steps = cmm.buildTransformationsFromProfiles([
        srgb,
        _labSpace(),
        _labSpace(),
        srgb,
      ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
      final rgb = cmm.apply(steps, Float64List.fromList([0.2, 0.5, 0.8]));
      expect(rgb[0], closeTo(0.2, 2e-3));
      expect(rgb[1], closeTo(0.5, 2e-3));
      expect(rgb[2], closeTo(0.8, 2e-3));
    });
  });

  group('Gray profiles', () {
    ColorProfile gray(String pcs, {bool withCurve = true}) {
      final builder = IccProfileBuilder(
        deviceClass: 'mntr',
        colorSpace: 'GRAY',
        pcs: pcs,
      )..add('wtpt', xyzType([d50]));
      if (withCurve) builder.add('kTRC', curvGammaType(2));
      return _parse(builder.build());
    }

    test('gray to XYZ scales the PCS white by the curve value', () {
      final steps = cmm.buildTransformations([
        _create(gray('XYZ '), isInput: true),
      ]);
      final xyz = cmm.apply(steps, Float64List.fromList([0.5]));
      expect(xyz[0], closeTo(0.9642 * 0.25, 1e-4));
      expect(xyz[1], closeTo(0.25, 1e-4));
      expect(xyz[2], closeTo(0.8249 * 0.25, 1e-4));
    });

    test('XYZ to gray reads Y through the inverse curve', () {
      final steps = cmm.buildTransformations([
        _create(gray('XYZ '), isInput: false),
      ]);
      final g = cmm.apply(steps, Float64List.fromList([0.24, 0.25, 0.2]));
      expect(g, hasLength(1));
      expect(g[0], closeTo(0.5, 1e-3));
    });

    test('a gray profile without a gray TRC is refused', () {
      expect(
        () => _create(gray('XYZ ', withCurve: false), isInput: true),
        throwsA(isA<MissingTagException>()),
      );
    });

    test('a gray profile with another PCS is refused', () {
      expect(
        () => _create(gray('GRAY'), isInput: true),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });
  });

  test('a named colour profile points to ColorProfileNamedColors', () {
    final named = _load('test/resources/iccdev/cmm-namedcolor-v4.icc');
    expect(
      () => _create(named, isInput: true),
      throwsA(
        isA<UnsupportedProfileException>().having(
          (e) => e.message,
          'message',
          contains('ColorProfileNamedColors'),
        ),
      ),
    );
  });

  group('buildTransformationsFromProfiles', () {
    test('alternates directions: RGB to CMYK to RGB', () {
      final steps = cmm.buildTransformationsFromProfiles([
        srgb,
        japan,
        japan,
        srgb,
      ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
      expect(steps.first.transform.isInput, isTrue);
      final rgb = cmm.apply(steps, Float64List.fromList([0.5, 0.5, 0.5]));
      expect(rgb, hasLength(3));
    });

    test('starts from the PCS when asked', () {
      final steps = cmm.buildTransformationsFromProfiles([
        japan,
      ], sourceIsPcs: true);
      expect(
        cmm.apply(steps, Float64List.fromList([0.5, 0.5, 0.5])),
        hasLength(4),
      );
    });

    test('a device link can follow an output profile', () {
      final steps = cmm.buildTransformationsFromProfiles([srgb, japan, link]);
      expect(
        cmm.apply(steps, Float64List.fromList([0.2, 0.4, 0.6])),
        hasLength(4),
      );
    });

    test('the profile after a device link takes its device values', () {
      // CMYK to CMYK, then CMYK to the PCS and on to RGB.
      final toPcs = cmm.buildTransformationsFromProfiles([link, japan]);
      expect(toPcs.map((s) => s.transform.isInput), [true, true]);
      expect(
        cmm.apply(toPcs, Float64List.fromList([0.1, 0.2, 0.3, 0.4])),
        hasLength(3),
      );

      final toRgb = cmm.buildTransformationsFromProfiles([
        link,
        japan,
        srgb,
      ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
      final byHand = cmm.buildTransformations([
        _create(link, isInput: true),
        _create(japan, isInput: true),
        _create(srgb, isInput: false),
      ]);
      final cmyk = Float64List.fromList([0.1, 0.2, 0.3, 0.4]);
      expect(cmm.apply(toRgb, cmyk), cmm.apply(byHand, cmyk));

      // Two links in a row.
      final twice = cmm.buildTransformationsFromProfiles([link, link]);
      expect(cmm.apply(twice, cmyk), hasLength(4));
    });

    test('a device link cannot follow a profile used to the PCS', () {
      expect(
        () => cmm.buildTransformationsFromProfiles([japan, link]),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('needs one intent per profile', () {
      expect(
        () => cmm.buildTransformationsFromProfiles(
          [srgb, japan],
          intents: [ColorProfileRenderingIntent.perceptual],
        ),
        throwsArgumentError,
      );
    });
  });
}
