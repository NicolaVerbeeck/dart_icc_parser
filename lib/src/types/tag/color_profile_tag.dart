import 'package:icc_parser/src/types/tag/basic/color_profile_basic_tags.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/types/tag/color_profile_unknown_tag.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut16.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut8.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_a_to_b.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut_b_to_a.dart';
import 'package:icc_parser/src/types/tag/named/color_profile_tag_named_color2.dart';
import 'package:icc_parser/src/types/tag/xyz/color_profile_xyz_tag.dart';
import 'package:icc_parser/src/utils/data_stream.dart';

abstract interface class ColorProfileTag {
  ColorProfileTagType get type;

  factory ColorProfileTag.fromBytes(DataStream stream, {required int size}) {
    final pos = stream.position;
    final signature = stream.readUnsigned32Number();
    stream.seek(pos);

    switch (tagTypeFromInt(signature)) {
      case ColorProfileTagType.icSigCurveType:
      case ColorProfileTagType.icSigParametricCurveType:
        return ColorProfileCurve.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigLut8Type:
        return ColorProfileTagLut8.fromBytes(stream);
      case ColorProfileTagType.icSigLut16Type:
        return ColorProfileTagLut16.fromBytes(stream);
      case ColorProfileTagType.icSigLutAtoBType:
        return ColorProfileTagLutAToB.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigLutBtoAType:
        return ColorProfileTagLutBToA.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigXYZType:
        return ColorProfileXYZTag.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigNamedColor2Type:
        return ColorProfileTagNamedColor2.fromBytes(stream);
      case ColorProfileTagType.icSigS15Fixed16ArrayType:
        return ColorProfileS15Fixed16ArrayTag.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigTextType:
        return ColorProfileTextTag.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigTextDescriptionType:
        return ColorProfileTextDescriptionTag.fromBytes(stream, size: size);
      case ColorProfileTagType.icSigMultiLocalizedUnicodeType:
        return ColorProfileMultiLocalizedUnicodeTag.fromBytes(
          stream,
          size: size,
        );
      case ColorProfileTagType.icSigSignatureType:
        return ColorProfileSignatureTag.fromBytes(stream);
      case ColorProfileTagType.icSigDateTimeType:
        return ColorProfileDateTimeTag.fromBytes(stream);
      case ColorProfileTagType.icSigMeasurementType:
        return ColorProfileMeasurementTag.fromBytes(stream);
      case ColorProfileTagType.icSigViewingConditionsType:
        return ColorProfileViewingConditionsTag.fromBytes(stream);
      case ColorProfileTagType.icSigChromaticityType:
        return ColorProfileChromaticityTag.fromBytes(stream);
      case ColorProfileTagType.icSigColorantTableType:
        return ColorProfileColorantTableTag.fromBytes(stream);
      //ignore: no_default_cases
      default:
        // Keep the bytes of types this library does not parse.
        return ColorProfileUnknownTag(signature.value, stream.readBytes(size));
    }
  }
}
