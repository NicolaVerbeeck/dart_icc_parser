import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/cmm/color_profile_transform.dart';
import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:meta/meta.dart';

/// The transform of a monochrome (gray TRC) profile, as iccDEV's
/// CIccXformMonochrome. As ICC.1:2022 F.2 says, the PCS value is the curve
/// value times the PCS white, in the PCS encoding; from the PCS, the gray
/// value is L (Lab) or Y (XYZ) over the white's, through the inverse curve.
@immutable
final class ColorProfileTransformMonochrome extends ColorProfileTransform {
  /// The gray curve, inverted for output transforms; null if identity.
  final ColorProfileCurve? curve;

  /// The PCS white in the internal PCS encoding.
  final Float64List pcsWhite;

  /// Whether the PCS is Lab rather than XYZ.
  final bool labPcs;

  const ColorProfileTransformMonochrome._({
    required this.curve,
    required this.pcsWhite,
    required this.labPcs,
    required super.profile,
    required super.doAdjustPCS,
    required super.isInput,
    required super.pcsScale,
    required super.pcsOffset,
  });

  /// Creates the transform of [profile]'s gray TRC tag.
  ///
  /// Throws a [MissingTagException] without a gray TRC, and a
  /// [BadSpaceLinkException] if the PCS is not XYZ or Lab.
  factory ColorProfileTransformMonochrome.create({
    required ColorProfile profile,
    required bool doAdjustPCS,
    required bool isInput,
    required Float64List? pcsScale,
    required Float64List? pcsOffset,
  }) {
    final tag = profile.findTag(ICCColorProfileTag.icSigGrayTRCTag);
    if (tag is! ColorProfileCurve) {
      throw MissingTagException(ICCColorProfileTag.icSigGrayTRCTag);
    }
    final pcs = resolveColorSpaceSignature(profile.header.pcs);
    if (pcs != ColorSpaceSignature.icSigXYZData &&
        pcs != ColorSpaceSignature.icSigLabData) {
      throw const BadSpaceLinkException();
    }
    final curve = isInput ? tag : tag.inverted();

    // The perceptual reference white, which is D50, in the PCS encoding.
    final white = Float64List.fromList([0.9642, 1.0, 0.8249]);
    ColorProfilePCSUtils.icXyzToPcs(white);
    final labPcs = pcs == ColorSpaceSignature.icSigLabData;
    if (labPcs) {
      ColorProfilePCSUtils.xyzToLab(source: white, dest: white, noClip: true);
    }

    return ColorProfileTransformMonochrome._(
      curve: curve.isIdentity ? null : curve,
      pcsWhite: white,
      labPcs: labPcs,
      profile: profile,
      doAdjustPCS: doAdjustPCS,
      isInput: isInput,
      pcsScale: pcsScale,
      pcsOffset: pcsOffset,
    );
  }

  @override
  Float64List apply(Float64List source, ColorProfileTransformationStep step) {
    final pixel = checkSourceAbsolute(source, step);
    if (isInput) {
      final gray = curve?.apply(pixel[0]) ?? pixel[0];
      return checkDestinationAbsolute(
        Float64List.fromList([
          pcsWhite[0] * gray,
          pcsWhite[1] * gray,
          pcsWhite[2] * gray,
        ]),
        step,
      );
    }
    final gray = labPcs ? pixel[0] / pcsWhite[0] : pixel[1] / pcsWhite[1];
    return Float64List.fromList([curve?.apply(gray) ?? gray]);
  }
}
