import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/cmm/color_profile_transform.dart';
import 'package:icc_parser/src/cmm/enums.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:meta/meta.dart';

/// Converts PCS values between the encoding of the API and the internal
/// encoding of the transform next to it, at the start or the end of a chain.
///
/// The API uses v4 Lab (L/100, (a+128)/255, (b+128)/255) and plain XYZ
/// (D50 white at Y = 1). Internally XYZ is scaled by 32768/65535, the
/// u1Fixed15 range of LUTs, and lut16 tags use the v2 Lab encoding. iccDEV
/// does the same with CIccPcsXform::ConnectFirst and ConnectLast.
@immutable
final class ColorProfilePcsEncodingTransform extends ColorProfileTransform {
  /// The colour space converted, Lab or XYZ.
  final ColorSpaceSignature space;

  /// Whether this converts from the API encoding to the internal one (at the
  /// start of a chain) rather than back (at the end).
  final bool toInternal;

  /// Whether the internal Lab encoding is the v2 one.
  final bool legacyLab;

  const ColorProfilePcsEncodingTransform._({
    required super.profile,
    required this.space,
    required this.toInternal,
    required this.legacyLab,
  }) : super(
         isInput: toInternal,
         doAdjustPCS: false,
         pcsScale: null,
         pcsOffset: null,
       );

  /// The conversion needed before [first], the first transform of a chain,
  /// or null if its input needs none.
  ///
  /// Only PCS values are converted: the input of a transform used from the
  /// PCS and of an abstract profile. Any other transform used to the PCS
  /// takes device values in its own encoding, as in iccDEV's
  /// CIccXform::GetSrcSpace: Lab as the LUT holds it and XYZ in the
  /// u1Fixed15 range of LUTs.
  ///
  /// An abstract profile gets no conversion to the v2 Lab encoding of a
  /// lut16: iccDEV's ConnectFirst does that only for a transform used from
  /// the PCS.
  static ColorProfilePcsEncodingTransform? before(
    ColorProfileTransform first,
  ) => first.pcsAtSource
      ? _create(
          first,
          first.getSourceColorSpace(),
          toInternal: true,
          legacyLab: !first.isInput && first.useLegacyPCS,
        )
      : null;

  /// The conversion needed after [last], the last transform of a chain, or
  /// null if its output needs none.
  ///
  /// The output of a transform used to the PCS is converted, as is that of
  /// a preview transform. This includes a device link whose destination is
  /// Lab or XYZ: iccDEV's CIccXform::GetDstSpace gives its values as PCS
  /// values. Device values of a transform used from the PCS, such as the
  /// Lab or XYZ data of a colour space profile, keep the encoding of the
  /// profile.
  static ColorProfilePcsEncodingTransform? after(ColorProfileTransform last) =>
      last.isInput || last.lutType == ColorProfileTransformLutType.preview
      ? _create(
          last,
          last.getDestinationColorSpace(),
          toInternal: false,
          legacyLab: last.useLegacyPCS,
        )
      : null;

  static ColorProfilePcsEncodingTransform? _create(
    ColorProfileTransform transform,
    ColorSpaceSignature space, {
    required bool toInternal,
    required bool legacyLab,
  }) {
    final needed = switch (space) {
      ColorSpaceSignature.icSigXYZData => true,
      ColorSpaceSignature.icSigLabData => legacyLab,
      _ => false,
    };
    if (!needed) return null;
    return ColorProfilePcsEncodingTransform._(
      profile: transform.profile,
      space: space,
      toInternal: toInternal,
      legacyLab: legacyLab,
    );
  }

  @override
  ColorSpaceSignature getSourceColorSpace() => space;

  @override
  ColorSpaceSignature getDestinationColorSpace() => space;

  @override
  Float64List apply(Float64List source, ColorProfileTransformationStep step) {
    final pixel = Float64List(3);
    if (space == ColorSpaceSignature.icSigXYZData) {
      const toPcs = 32768.0 / 65535.0;
      final factor = toInternal ? toPcs : 1 / toPcs;
      for (var i = 0; i < 3; ++i) {
        pixel[i] = source[i] * factor;
      }
    } else if (toInternal) {
      ColorProfilePCSUtils.lab4ToLab2(source: source, dest: pixel);
    } else {
      ColorProfilePCSUtils.lab2ToLab4(
        source: source,
        dest: pixel,
        noClip: true,
      );
    }
    return pixel;
  }
}
