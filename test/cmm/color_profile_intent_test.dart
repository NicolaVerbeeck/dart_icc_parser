import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';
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

ColorProfileTransform _create(
  ColorProfile profile, {
  required ColorProfileRenderingIntent intent,
  bool isInput = true,
  bool blackPointCompensation = false,
}) => ColorProfileTransform.create(
  profile: profile,
  isInput: isInput,
  intent: intent,
  interpolation: ColorProfileInterpolation.tetrahedral,
  lutType: ColorProfileTransformLutType.color,
  useD2BTags: false,
  blackPointCompensation: blackPointCompensation,
);

/// A matrix/TRC profile with an identity matrix in D50 terms and the given
/// media white point.
ColorProfile _display(
  List<double>? mediaWhite, {
  List<double> illuminant = d50,
}) {
  final builder =
      IccProfileBuilder(
          deviceClass: 'mntr',
          colorSpace: 'RGB ',
          pcs: 'XYZ ',
          version: 0x02400000,
          illuminant: illuminant,
        )
        ..add(
          'rXYZ',
          xyzType([
            [0.9642, 0, 0],
          ]),
        )
        ..add(
          'gXYZ',
          xyzType([
            [0, 1, 0],
          ]),
        )
        ..add(
          'bXYZ',
          xyzType([
            [0, 0, 0.8249],
          ]),
        )
        ..add('rTRC', curvIdentityType())
        ..share('gTRC', 'rTRC')
        ..share('bTRC', 'rTRC');
  if (mediaWhite != null) builder.add('wtpt', xyzType([mediaWhite]));
  return _parse(builder.build());
}

List<double> _apply(ColorProfileTransform transform, List<double> input) {
  final cmm = ColorProfileCmm();
  return cmm.apply(
    cmm.buildTransformations([transform]),
    Float64List.fromList(input),
  );
}

void main() {
  group('Absolute colorimetric intent', () {
    test('scales the PCS by the media white over the PCS white', () {
      final profile = _display([0.9, 0.95, 0.75]);
      final xyz = _apply(
        _create(
          profile,
          intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
        ),
        [1, 1, 1],
      );
      expect(xyz[0], closeTo(0.9, 1e-4));
      expect(xyz[1], closeTo(0.95, 1e-4));
      expect(xyz[2], closeTo(0.75, 1e-4));
    });

    test('scales back in the output direction', () {
      final profile = _display([0.9, 0.95, 0.75]);
      final rgb = _apply(
        _create(
          profile,
          intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
          isInput: false,
        ),
        [0.9, 0.95, 0.75],
      );
      for (final v in rgb) {
        expect(v, closeTo(1, 1e-3));
      }
    });

    test('is relative colorimetric when the media white is the PCS white', () {
      final profile = _display(d50);
      final absolute = _apply(
        _create(
          profile,
          intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
        ),
        [0.4, 0.5, 0.6],
      );
      final relative = _apply(
        _create(
          profile,
          intent: ColorProfileRenderingIntent.icRelativeColorimetric,
        ),
        [0.4, 0.5, 0.6],
      );
      // D50 as a profile stores it (s15Fixed16) is not exactly the 0.9642
      // and 0.8249 of the PCS white: iccDEV scales by their ratio, which is
      // 1 to within 1e-5.
      for (var i = 0; i < 3; ++i) {
        expect(absolute[i], closeTo(relative[i], 1e-5));
      }
    });

    test('uses the header illuminant without a media white point', () {
      // As iccDEV's getMediaWhiteXYZ: the intent is then the same as
      // relative colorimetric.
      final profile = _display(null);
      for (final isInput in [true, false]) {
        final absolute = _apply(
          _create(
            profile,
            intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
            isInput: isInput,
          ),
          [0.4, 0.5, 0.6],
        );
        final relative = _apply(
          _create(
            profile,
            intent: ColorProfileRenderingIntent.icRelativeColorimetric,
            isInput: isInput,
          ),
          [0.4, 0.5, 0.6],
        );
        for (var i = 0; i < 3; ++i) {
          expect(absolute[i], closeTo(relative[i], 1e-5));
        }
      }
    });

    test('scales from D50 whatever the header illuminant', () {
      // The PCS white of a v2 or v4 profile is D50: a header that says
      // otherwise, or says nothing, does not change the scale.
      for (final illuminant in [
        [0.9505, 1.0, 1.089],
        [0.0, 0.0, 0.0],
      ]) {
        final xyz = _apply(
          _create(
            _display([0.9, 0.95, 0.75], illuminant: illuminant),
            intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
          ),
          [1, 1, 1],
        );
        expect(xyz[0], closeTo(0.9, 1e-4), reason: '$illuminant');
        expect(xyz[1], closeTo(0.95, 1e-4), reason: '$illuminant');
        expect(xyz[2], closeTo(0.75, 1e-4), reason: '$illuminant');
      }
    });
  });

  group('Saturation intent', () {
    test('uses the A2B2 tag', () {
      final japan = _load('test/resources/JapanColor2011Coated.icc');
      final cmyk = [0.2, 0.9, 0.1, 0.1];
      final saturation = _apply(
        _create(japan, intent: ColorProfileRenderingIntent.saturation),
        cmyk,
      );
      final perceptual = _apply(
        _create(japan, intent: ColorProfileRenderingIntent.perceptual),
        cmyk,
      );
      expect(saturation, isNot(perceptual));
    });
  });

  group('Black point compensation', () {
    final japan = _load('test/resources/JapanColor2011Coated.icc');
    final srgb = _load('test/resources/sRGB_v4_ICC_preference.icc');

    test('maps the source black to the destination black', () {
      final cmm = ColorProfileCmm();
      final withBpc = cmm.buildTransformationsFromProfiles(
        [srgb, japan],
        intent: ColorProfileRenderingIntent.icRelativeColorimetric,
        blackPointCompensation: true,
      );
      final without = cmm.buildTransformationsFromProfiles([
        srgb,
        japan,
      ], intent: ColorProfileRenderingIntent.icRelativeColorimetric);
      final black = Float64List.fromList([0, 0, 0]);
      // Relative colorimetric alone clips the darker sRGB black; with BPC it
      // lands on the printer's black.
      expect(cmm.apply(withBpc, black), isNot(cmm.apply(without, black)));
    });

    test('does not apply with absolute colorimetric intent', () {
      expect(
        () => _create(
          japan,
          intent: ColorProfileRenderingIntent.icAbsoluteColorimetric,
          blackPointCompensation: true,
        ),
        throwsA(isA<UnsupportedProfileException>()),
      );
    });

    test('does not apply to device links', () {
      expect(
        () => _create(
          _load('test/resources/golden/v4-link-cmyk-cmyk.icc'),
          intent: ColorProfileRenderingIntent.perceptual,
          blackPointCompensation: true,
        ),
        throwsA(isA<UnsupportedProfileException>()),
      );
    });

    test('does not apply to a colour space without a known black', () {
      // A colour space profile with Lab data: iccDEV's calcSrcBlackPoint
      // knows the black of RGB, gray and ink spaces only.
      final identity = [
        curvIdentityType(),
        curvIdentityType(),
        curvIdentityType(),
      ];
      final labSpace = _parse(
        (IccProfileBuilder(deviceClass: 'spac', colorSpace: 'Lab ', pcs: 'Lab ')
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
      expect(
        () => _create(
          labSpace,
          intent: ColorProfileRenderingIntent.icRelativeColorimetric,
          blackPointCompensation: true,
        ),
        throwsA(isA<UnsupportedProfileException>()),
      );
    });

    test('is skipped for device links in a chain built from profiles', () {
      final cmm = ColorProfileCmm();
      final steps = cmm.buildTransformationsFromProfiles(
        [srgb, japan, _load('test/resources/golden/v4-link-cmyk-cmyk.icc')],
        intent: ColorProfileRenderingIntent.icRelativeColorimetric,
        blackPointCompensation: true,
      );
      expect(
        cmm.apply(steps, Float64List.fromList([0.2, 0.4, 0.6])),
        hasLength(4),
      );
    });
  });
}
