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

ColorProfileTransform _create(
  ColorProfile profile, {
  bool isInput = true,
  bool useD2BTags = false,
}) => ColorProfileTransform.create(
  profile: profile,
  isInput: isInput,
  intent: ColorProfileRenderingIntent.perceptual,
  interpolation: ColorProfileInterpolation.tetrahedral,
  lutType: ColorProfileTransformLutType.color,
  useD2BTags: useD2BTags,
);

/// An RGB profile with a Lab PCS and the given A2B0 tag.
Uint8List _rgbWithAToB0(Uint8List aToB0) =>
    (IccProfileBuilder(deviceClass: 'scnr', colorSpace: 'RGB ', pcs: 'Lab ')
          ..add('wtpt', xyzType([d50]))
          ..add('A2B0', aToB0))
        .build();

final _throwsFormat = throwsA(isA<IccFormatException>());

void main() {
  group('Profile structure', () {
    test('rejects data without the acsp signature', () {
      final bytes = _rgbWithAToB0(
        lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)),
      );
      bytes[36] = 0x41;
      expect(() => _parse(bytes), _throwsFormat);
    });

    test('rejects data shorter than a header and tag count', () {
      expect(() => _parse(Uint8List(100)), _throwsFormat);
    });

    test('rejects a tag count the data cannot hold, without allocating it', () {
      final bytes = _rgbWithAToB0(
        lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)),
      );
      ByteData.sublistView(bytes).setUint32(128, 0x7FFFFFFF);
      expect(() => _parse(bytes), _throwsFormat);
    });

    test('rejects a tag outside the profile', () {
      final bytes = _rgbWithAToB0(
        lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)),
      );
      // The A2B0 entry is the second one: point it past the end.
      ByteData.sublistView(bytes).setUint32(132 + 12 + 4, bytes.length);
      final profile = _parse(bytes);
      expect(
        () => profile.findTag(ICCColorProfileTag.icSigAToB0Tag),
        _throwsFormat,
      );
    });

    test('reads a tag only up to its size', () {
      final bytes =
          (IccProfileBuilder(
                  deviceClass: 'mntr',
                  colorSpace: 'RGB ',
                  pcs: 'XYZ ',
                )
                ..add(
                  'tech',
                  (ByteWriter()
                        ..signature('sig ')
                        ..u32(0)
                        ..signature('CRT '))
                      .takeBytes(),
                )
                ..add('wtpt', xyzType([d50])))
              .build();
      expect(
        _parse(bytes).findTag(ICCColorProfileTag.icSigTechnologyTag),
        isA<ColorProfileSignatureTag>(),
      );
      // Cut to 8 bytes, the 'sig ' tag has no room for its signature: the
      // 4 bytes after it belong to the 'wtpt' tag.
      ByteData.sublistView(bytes).setUint32(132 + 8, 8);
      expect(
        () => _parse(bytes).findTag(ICCColorProfileTag.icSigTechnologyTag),
        _throwsFormat,
      );
    });

    test('keeps parsed tags up to the size of the profile', () {
      Uint8List profile() =>
          (IccProfileBuilder(
                  deviceClass: 'mntr',
                  colorSpace: 'RGB ',
                  pcs: 'XYZ ',
                )
                ..add('rTRC', curvSampled(1000, (x) => x))
                ..share('gTRC', 'rTRC')
                ..share('bTRC', 'rTRC')
                ..add('zzzz', Uint8List(64)))
              .build();
      ColorProfileTag? tag(ColorProfile p, ICCColorProfileTag t) =>
          p.findTag(t);
      const r = ICCColorProfileTag.icSigRedTRCTag;
      const g = ICCColorProfileTag.icSigGreenTRCTag;

      // Tags that share their data share the parsed tag.
      final shared = _parse(profile());
      expect(identical(tag(shared, r), tag(shared, g)), isTrue);

      // A gTRC 4 bytes longer than rTRC overlaps it: both would keep the
      // 1000 entry curve, more than the 2256 bytes of the profile, so gTRC
      // is parsed on every call.
      final bytes = profile();
      ByteData.sublistView(bytes).setUint32(132 + 12 + 8, 2012 + 4);
      final overlapping = _parse(bytes);
      expect(identical(tag(overlapping, r), tag(overlapping, r)), isTrue);
      expect(identical(tag(overlapping, g), tag(overlapping, g)), isFalse);
      expect(
        (tag(overlapping, g)! as ColorProfileTagCurve).curve,
        (tag(overlapping, r)! as ColorProfileTagCurve).curve,
      );
    });

    test('keeps tags of unknown types as bytes', () {
      final builder =
          IccProfileBuilder(
            deviceClass: 'mntr',
            colorSpace: 'RGB ',
            pcs: 'XYZ ',
          )..add(
            'desc',
            (ByteWriter()
                  ..signature('zzzz')
                  ..u32(0)
                  ..u32(42))
                .takeBytes(),
          );
      final tag = _parse(builder.build())
          .findTag(ICCColorProfileTag.icSigProfileDescriptionTag);
      expect(tag, isA<ColorProfileUnknownTag>());
      final unknown = tag! as ColorProfileUnknownTag;
      expect(unknown.typeSignature, sig('zzzz'));
      expect(unknown.data, hasLength(12));
    });
  });

  group('Tag contents', () {
    test('rejects a curve count the tag cannot hold', () {
      final curve = ByteWriter()
        ..signature('curv')
        ..u32(0)
        ..u32(0x7FFFFFFF);
      final builder = IccProfileBuilder(
        deviceClass: 'mntr',
        colorSpace: 'RGB ',
        pcs: 'XYZ ',
      )..add('rTRC', curve.takeBytes());
      final profile = _parse(builder.build());
      expect(
        () => profile.findTag(ICCColorProfileTag.icSigRedTRCTag),
        _throwsFormat,
      );
    });

    for (final (name, mutate) in <(String, void Function(ByteData))>[
      ('a grid of 1 point', (d) => d.setUint8(10, 1)),
      ('no inputs', (d) => d.setUint8(8, 0)),
      ('16 inputs', (d) => d.setUint8(8, 16)),
      ('1 table entry', (d) => d.setUint16(48, 1)),
      ('5000 table entries', (d) => d.setUint16(50, 5000)),
    ]) {
      test('rejects a lut16 with $name', () {
        final lut = lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v));
        mutate(ByteData.sublistView(lut));
        final profile = _parse(_rgbWithAToB0(lut));
        expect(
          () => profile.findTag(ICCColorProfileTag.icSigAToB0Tag),
          _throwsFormat,
        );
      });
    }

    test('rejects a lutAtoB CLUT with a precision of 3', () {
      final lut = lutAToBType(
        inputChannels: 3,
        outputChannels: 3,
        aCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        clut: Clut.sample([2, 2, 2], 3, (v) => v),
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      );
      final data = ByteData.sublistView(lut);
      final clutOffset = data.getUint32(24);
      data.setUint8(clutOffset + 16, 3);
      final profile = _parse(_rgbWithAToB0(lut));
      expect(
        () => profile.findTag(ICCColorProfileTag.icSigAToB0Tag),
        _throwsFormat,
      );
    });

    for (final (name, grid) in [
      ('a grid of 1 point', 1),
      ('more grid points than its data holds', 255),
    ]) {
      test('rejects a lutAtoB CLUT with $name', () {
        final lut = lutAToBType(
          inputChannels: 3,
          outputChannels: 3,
          aCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
          clut: Clut.sample([2, 2, 2], 3, (v) => v),
          bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        );
        final data = ByteData.sublistView(lut);
        final clutOffset = data.getUint32(24);
        data.setUint8(clutOffset + 1, grid);
        final profile = _parse(_rgbWithAToB0(lut));
        expect(
          () => profile.findTag(ICCColorProfileTag.icSigAToB0Tag),
          _throwsFormat,
        );
      });
    }

    test('rejects a lutAtoB element offset outside the tag', () {
      final lut = lutAToBType(
        inputChannels: 3,
        outputChannels: 3,
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      );
      ByteData.sublistView(lut).setUint32(12, lut.length + 4);
      final profile = _parse(_rgbWithAToB0(lut));
      expect(
        () => profile.findTag(ICCColorProfileTag.icSigAToB0Tag),
        _throwsFormat,
      );
    });
  });

  group('Transforms', () {
    test('reject a LUT whose inputs do not match the colour space', () {
      final lut = lut16Type(
        clut: Clut.sample([2, 2, 2, 2], 3, (v) => v.sublist(0, 3)),
      );
      expect(() => _create(_parse(_rgbWithAToB0(lut))), _throwsFormat);
    });

    test('reject a LUT whose outputs do not match the PCS', () {
      final lut = lut16Type(clut: Clut.sample([2, 2, 2], 1, (v) => [v[0]]));
      expect(() => _create(_parse(_rgbWithAToB0(lut))), _throwsFormat);
    });

    test('reject a matrix/TRC profile with an empty colorant tag', () {
      final builder =
          IccProfileBuilder(
              deviceClass: 'mntr',
              colorSpace: 'RGB ',
              pcs: 'XYZ ',
            )
            ..add('rXYZ', xyzType([]))
            ..add('gXYZ', xyzType([d50]))
            ..add('bXYZ', xyzType([d50]))
            ..add('rTRC', curvGammaType(2.2))
            ..share('gTRC', 'rTRC')
            ..share('bTRC', 'rTRC');
      expect(() => _create(_parse(builder.build())), _throwsFormat);
    });

    test('fall back from a D2B0 tag this library cannot use to A2B0', () {
      final builder =
          IccProfileBuilder(
              deviceClass: 'scnr',
              colorSpace: 'RGB ',
              pcs: 'Lab ',
            )
            ..add('wtpt', xyzType([d50]))
            ..add('A2B0', lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)))
            ..add(
              'D2B0',
              (ByteWriter()
                    ..signature('mpet')
                    ..u32(0)
                    ..u16(3)
                    ..u16(3)
                    ..u32(0))
                  .takeBytes(),
            );
      final profile = _parse(builder.build());
      final transform = _create(profile, useD2BTags: true);
      final cmm = ColorProfileCmm();
      final result = cmm.apply(
        cmm.buildTransformations([transform]),
        Float64List.fromList([0.25, 0.5, 0.75]),
      );
      expect(result, hasLength(3));
    });

    test('reject a PCS connection that is not Lab or XYZ', () {
      // A gray PCS: the LUT has the one output it needs, but there is no
      // conversion from it to the Lab PCS of the next profile.
      final gray = _parse(
        (IccProfileBuilder(deviceClass: 'scnr', colorSpace: 'RGB ', pcs: 'GRAY')
              ..add('wtpt', xyzType([d50]))
              ..add(
                'A2B0',
                lut16Type(clut: Clut.sample([2, 2, 2], 1, (v) => [v[0]])),
              ))
            .build(),
      );
      final lab = _parse(
        (IccProfileBuilder(deviceClass: 'scnr', colorSpace: 'RGB ', pcs: 'Lab ')
              ..add('wtpt', xyzType([d50]))
              ..add(
                'A2B0',
                lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)),
              )
              ..add(
                'B2A0',
                lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v)),
              ))
            .build(),
      );
      final cmm = ColorProfileCmm();
      expect(
        () => cmm.buildTransformations([
          _create(gray),
          _create(lab, isInput: false),
        ]),
        throwsA(isA<BadSpaceLinkException>()),
      );
    });

    test('reject an empty list of transforms or steps', () {
      final cmm = ColorProfileCmm();
      expect(() => cmm.buildTransformations([]), throwsArgumentError);
      expect(
        () => cmm.apply([], Float64List.fromList([0.5, 0.5, 0.5])),
        throwsArgumentError,
      );
    });

    test('reject a source pixel with too few values', () {
      final profile = _parse(
        _rgbWithAToB0(lut16Type(clut: Clut.sample([2, 2, 2], 3, (v) => v))),
      );
      final cmm = ColorProfileCmm();
      final steps = cmm.buildTransformations([_create(profile)]);
      expect(
        () => cmm.apply(steps, Float64List.fromList([0.5, 0.5])),
        throwsArgumentError,
      );
    });
  });
}
