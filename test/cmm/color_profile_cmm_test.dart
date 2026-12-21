import 'dart:io';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_transform.dart';
import 'package:icc_parser/src/cmm/enums.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_enums.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:test/test.dart';

void main() {
  group('ColorProfileCmm tests', () {
    test('Test convert cmyk to rgb', () {
      final files = [
        'test/resources/JapanColor2011Coated.icc',
        'test/resources/sRGB_v4_ICC_preference.icc',
      ];
      final transformations = files.mapIndexed((index, e) {
        final bytes = ByteData.view(File(e).readAsBytesSync().buffer);
        final stream = DataStream(
          data: bytes,
          offset: 0,
          length: bytes.lengthInBytes,
        );
        final profile = ColorProfile.fromBytes(stream);
        return ColorProfileTransform.create(
          profile: profile,
          isInput: index == 0,
          intent: ColorProfileRenderingIntent.perceptual,
          interpolation: ColorProfileInterpolation.tetrahedral,
          lutType: ColorProfileTransformLutType.color,
          useD2BTags: true,
        );
      }).toList();
      final cmm = ColorProfileCmm();

      final finalTransformations = cmm.buildTransformations(transformations);
      var col = cmm.apply(
        finalTransformations,
        Float64List.fromList([0.0, 0.0, 0, 0]),
      );
      expect(_toRGBByte(col), [255, 255, 255]);
      col = cmm.apply(
        finalTransformations,
        Float64List.fromList([0.0, 7 / 255, 246 / 255, 159 / 255]),
      );
      expect(_toRGBByte(col), [147, 147, 30]);
      col = cmm.apply(
        finalTransformations,
        Float64List.fromList([255 / 255, 0, 0, 0]),
      );
      expect(_toRGBByte(col), [18, 208, 254]);
    });
    test(
      'Profile read from a view at an offset converts like its own buffer',
      () {
        final bytes = File('test/resources/JapanColor2011Coated.icc')
            .readAsBytesSync();
        // The same profile, embedded 1000 bytes into a larger buffer.
        final larger = Uint8List(1000 + bytes.length + 100)
          ..fillRange(0, 1000, 0xAB)
          ..setAll(1000, bytes);
        final view = ByteData.sublistView(larger, 1000, 1000 + bytes.length);

        final own = _parse(ByteData.sublistView(Uint8List.fromList(bytes)));
        final embedded = _parse(view);

        expect(embedded.header.cmmType, own.header.cmmType);
        expect(embedded.header.profileID, own.header.profileID);
        expect(embedded.write(), own.write());

        for (final cmyk in [
          [0.5, 0.4, 0.4, 0.1],
          [0.0, 7 / 255, 246 / 255, 159 / 255],
          [1.0, 0.0, 0.0, 0.0],
          [0.2, 0.9, 0.1, 0.5],
        ]) {
          final input = Float64List.fromList(cmyk);
          expect(_toPcs(embedded, input), _toPcs(own, input), reason: '$cmyk');
        }
      },
    );
  });
}

ColorProfile _parse(ByteData data) => ColorProfile.fromBytes(
  DataStream(data: data, offset: 0, length: data.lengthInBytes),
);

Float64List _toPcs(ColorProfile profile, Float64List input) {
  final cmm = ColorProfileCmm();
  final steps = cmm.buildTransformations([
    ColorProfileTransform.create(
      profile: profile,
      isInput: true,
      intent: ColorProfileRenderingIntent.icRelativeColorimetric,
      interpolation: ColorProfileInterpolation.tetrahedral,
      lutType: ColorProfileTransformLutType.color,
      useD2BTags: false,
    ),
  ]);
  return cmm.apply(steps, input);
}

List<int> _toRGBByte(Float64List list) {
  return list.map((e) => (e * 255).round().clamp(0, 255)).toList();
}
