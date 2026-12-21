import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_bpc.dart';
import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/cmm/color_profile_transform_3d.dart';
import 'package:icc_parser/src/cmm/color_profile_transform_4d.dart';
import 'package:icc_parser/src/cmm/color_profile_transform_matrix_trc.dart';
import 'package:icc_parser/src/cmm/color_profile_transform_monochrome.dart';
import 'package:icc_parser/src/cmm/color_profile_transform_nd.dart';
import 'package:icc_parser/src/cmm/enums.dart';
import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_enums.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_mbb.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut16.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_tag_lut8.dart';
import 'package:icc_parser/src/types/tag/xyz/color_profile_xyz_tag.dart';
import 'package:meta/meta.dart';

/// A color space transformation holder based on a [ColorProfile].
@immutable
abstract class ColorProfileTransform {
  /// The [ColorProfile] that is used as source for the transformation
  final ColorProfile profile;

  /// Whether to adjust the PCS (Profile Connection Space) or not.
  final bool doAdjustPCS;

  /// Whether the transformation is an input or output transformation.
  final bool isInput;

  /// The optional PCS scale.
  final Float64List? pcsScale;

  /// The optional PCS offset.
  final Float64List? pcsOffset;

  /// Which tags the transform uses: colour, gamut or preview.
  final ColorProfileTransformLutType lutType;

  /// For a preview transform in absolute colorimetric intent, the scale from
  /// relative to absolute colorimetric of the PCS it gives (media white over
  /// PCS white, without offset); null otherwise. As iccDEV's
  /// m_PCSPreviewDstScale.
  final Float64List? previewDestinationScale;

  /// Create a new [ColorProfileTransform].
  const ColorProfileTransform({
    required this.profile,
    required this.doAdjustPCS,
    required this.isInput,
    required this.pcsScale,
    required this.pcsOffset,
    this.lutType = ColorProfileTransformLutType.color,
    this.previewDestinationScale,
  });

  /// Apply the transformation to the [source] using extra information from [step]
  /// [source] must hold at least the number of channels defined for this
  /// transform in [ColorProfile] (depending on input or output)
  Float64List apply(Float64List source, ColorProfileTransformationStep step);

  /// Create a new [ColorProfileTransform] from a [ColorProfile] definition
  /// Note that not all transformations are supported at this time, an
  /// exception will be thrown if an unsupported transformation is found.
  ///
  /// Throws a [BadSpaceLinkException] for a device link used from the PCS,
  /// and for an abstract profile whose data colour space or PCS is not Lab
  /// or XYZ.
  factory ColorProfileTransform.create({
    required ColorProfile profile,
    required bool isInput,
    required ColorProfileRenderingIntent intent,
    required ColorProfileInterpolation interpolation,
    required ColorProfileTransformLutType lutType,
    required bool useD2BTags,
    bool blackPointCompensation = false,
  }) {
    var renderIntent = intent;
    var input = isInput;

    switch (profile.header.resolvedDeviceClass) {
      case DeviceClass.link:
        // A device link goes from device to device: it has no PCS side.
        if (!isInput) throw const BadSpaceLinkException();
        renderIntent = ColorProfileRenderingIntent.perceptual;
      case DeviceClass.abstract:
        // An abstract profile goes from PCS to PCS, through its A2B0 tag, so
        // ICC.1 wants its data colour space and its PCS to be Lab or XYZ.
        // Any other space would make this transform take or give device
        // values where PCS values are expected.
        if (!isSpaceColorimetricPCS(profile.header.resolvedColorSpace) ||
            !isSpaceColorimetricPCS(
              resolveColorSpaceSignature(profile.header.pcs),
            )) {
          throw const BadSpaceLinkException();
        }
        input = true;
        renderIntent = ColorProfileRenderingIntent.perceptual;
      case DeviceClass.namedColor:
        throw const UnsupportedProfileException(
          'A named colour profile converts colour names, not colour values: '
          'read it with ColorProfileNamedColors',
        );
      // ignore: no_default_cases
      default:
        break;
    }
    switch (lutType) {
      case ColorProfileTransformLutType.color:
        return _createLutColorTransform(
          profile: profile,
          isInput: input,
          intent: renderIntent,
          interpolation: interpolation,
          useD2BTags: useD2BTags,
          blackPointCompensation: blackPointCompensation,
        );
      case ColorProfileTransformLutType.gamut:
      case ColorProfileTransformLutType.preview:
        return _createGamutOrPreview(
          profile: profile,
          lutType: lutType,
          intent: renderIntent,
          interpolation: interpolation,
          blackPointCompensation: blackPointCompensation,
          useD2BTags: useD2BTags,
        );
    }
  }

  @protected
  Float64List checkSourceAbsolute(
    Float64List source,
    ColorProfileTransformationStep step,
  ) {
    if (doAdjustPCS && !isInput && step.useSourcePCSConversion) {
      return adjustPCS(source);
    }
    return source;
  }

  @protected
  Float64List checkDestinationAbsolute(
    Float64List source,
    ColorProfileTransformationStep step,
  ) {
    if (adjustsPcsOut && step.useDestinationPCSConversion) {
      return adjustPCS(source, scale: outPcsScale, offset: outPcsOffset);
    }
    return source;
  }

  /// Adjusts the first 3 values of [source], a PCS colour, and returns them:
  /// in XYZ, times [scale] plus [offset], which default to [pcsScale] and
  /// [pcsOffset].
  @protected
  Float64List adjustPCS(
    Float64List source, {
    Float64List? scale,
    Float64List? offset,
  }) {
    final s = scale ?? pcsScale!;
    final o = offset ?? pcsOffset!;

    final space = resolveColorSpaceSignature(profile.header.pcs);

    final dest = Float64List(3);
    if (space == ColorSpaceSignature.icSigLabData) {
      if (useLegacyPCS) {
        ColorProfilePCSUtils.lab2ToXyz(
          source: source,
          dest: dest,
          noClip: true,
        );
      } else {
        ColorProfilePCSUtils.labToXyz(source: source, dest: dest, noClip: true);
      }
    } else {
      dest[0] = source[0];
      dest[1] = source[1];
      dest[2] = source[2];
    }

    dest[0] = dest[0] * s[0] + o[0];
    dest[1] = dest[1] * s[1] + o[1];
    dest[2] = dest[2] * s[2] + o[2];

    if (space == ColorSpaceSignature.icSigLabData) {
      if (useLegacyPCS) {
        ColorProfilePCSUtils.xyzToLab2(source: dest, dest: dest, noClip: true);
      } else {
        ColorProfilePCSUtils.xyzToLab(source: dest, dest: dest, noClip: true);
      }
    }
    return dest;
  }

  @protected
  @visibleForTesting
  bool get useLegacyPCS => false;

  @protected
  @visibleForTesting
  bool get isAbstract =>
      profile.header.resolvedDeviceClass == DeviceClass.abstract;

  /// Whether the values this transform takes are PCS values: true when it
  /// is used from the PCS, and for an abstract profile.
  bool get pcsAtSource => !isInput || isAbstract;

  /// Whether the values this transform gives are PCS values: true when it is
  /// used to the PCS, and for a preview transform, which goes from PCS to
  /// PCS. A device link gives device values, except when its destination is
  /// Lab or XYZ: like iccDEV's CIccCmm::CheckPCSConnections, those connect
  /// as PCS values, to an abstract profile for example.
  bool get pcsAtDestination {
    if (lutType == ColorProfileTransformLutType.preview) return true;
    if (!isInput) return false;
    if (profile.header.resolvedDeviceClass != DeviceClass.link) return true;
    return isSpaceColorimetricPCS(getDestinationColorSpace());
  }

  /// Whether a PCS adjustment applies to the PCS values this transform
  /// gives: when it is used to the PCS, and for a preview transform in
  /// absolute colorimetric intent.
  bool get adjustsPcsOut =>
      (doAdjustPCS && isInput) || previewDestinationScale != null;

  /// The scale of the adjustment of the PCS values this transform gives.
  /// See [adjustsPcsOut].
  Float64List get outPcsScale => previewDestinationScale ?? pcsScale!;

  /// The offset of the adjustment of the PCS values this transform gives.
  /// See [adjustsPcsOut].
  Float64List get outPcsOffset =>
      previewDestinationScale != null ? Float64List(3) : pcsOffset!;

  /// Whether the PCS adjustment applies to the PCS values this transform
  /// takes, that is when it is used from the PCS.
  bool get adjustsPcsIn => doAdjustPCS && !isInput;

  /// lut8 and lut16 tags apply their matrix to XYZ input only.
  static ColorProfileMBB _forInputSpace(
    ColorProfileMBB tag,
    ColorSpaceSignature space,
  ) {
    if (space != ColorSpaceSignature.icSigXYZData || tag.matrix != null) {
      return tag;
    }
    return switch (tag) {
      final ColorProfileTagLut16 lut => lut.withXyzInput(),
      final ColorProfileTagLut8 lut => lut.withXyzInput(),
      _ => tag,
    };
  }

  /// A gamut or preview transform, as iccDEV's CIccXform::Create: a 3D LUT
  /// from the PCS, through the gamut tag or the preview tag of the intent.
  static ColorProfileTransform _createGamutOrPreview({
    required ColorProfile profile,
    required ColorProfileTransformLutType lutType,
    required ColorProfileRenderingIntent intent,
    required ColorProfileInterpolation interpolation,
    required bool blackPointCompensation,
    required bool useD2BTags,
  }) {
    final ICCColorProfileTag signature;
    ColorProfileTag? tag;
    if (lutType == ColorProfileTransformLutType.gamut) {
      signature = ICCColorProfileTag.icSigGamutTag;
      tag = profile.findTag(signature);
    } else {
      // Absolute colorimetric uses the relative colorimetric preview tag.
      signature = ICCColorProfileTag.icSigPreview0Tag.offsetWithIntent(intent);
      tag = profile.findTag(signature);
      tag ??= profile.findTag(ICCColorProfileTag.icSigPreview0Tag);
    }
    if (tag == null) throw MissingTagException(signature);
    _requireLut(tag);
    final pcs = resolveColorSpaceSignature(profile.header.pcs);
    if (!isSpacePCS(pcs)) throw const BadSpaceLinkException();
    final params = _begin(
      intent: intent,
      blackPointCompensation: blackPointCompensation,
      useD2BTags: useD2BTags,
      profile: profile,
      hasPerceptualHandling: true,
      isInput: false,
    );
    // In absolute colorimetric intent, the PCS coming out of a preview goes
    // back from relative to absolute colorimetric, as in iccDEV's
    // CIccXform::Begin and GetDstPcsAdjust.
    final previewDestinationScale =
        lutType == ColorProfileTransformLutType.preview &&
            intent == ColorProfileRenderingIntent.icAbsoluteColorimetric
        ? _absoluteScale(profile, isInput: true)
        : null;
    return _createTransformFromTypeAndTag(
      type: ColorProfileTransformType.transform3D,
      previewDestinationScale: previewDestinationScale,
      tag: tag,
      tagInputSpace: pcs,
      tagOutputSpace: lutType == ColorProfileTransformLutType.gamut
          ? ColorSpaceSignature.icSigGamutData
          : pcs,
      profile: profile,
      doAdjustPCS: params.adjustPCS,
      isInput: false,
      srcPCSConversion: true,
      dstPCSConversion: true,
      pcsScale: params.pcsScale,
      pcsOffset: params.pcsOffset,
      interpolation: interpolation,
      lutType: lutType,
    );
  }

  static ColorProfileTransform _createMonochrome(
    ColorProfile profile, {
    required bool isInput,
    required ColorProfileRenderingIntent intent,
    required bool blackPointCompensation,
    required bool useD2BTags,
  }) {
    final params = _begin(
      intent: intent,
      blackPointCompensation: blackPointCompensation,
      useD2BTags: useD2BTags,
      profile: profile,
      hasPerceptualHandling: false,
      isInput: isInput,
    );
    return ColorProfileTransformMonochrome.create(
      profile: profile,
      doAdjustPCS: params.adjustPCS,
      isInput: isInput,
      pcsScale: params.pcsScale,
      pcsOffset: params.pcsOffset,
    );
  }

  /// A D2Bx or B2Dx tag this library can use, or null to fall back to the
  /// A2Bx and B2Ax tags, as iccDEV does for elements it does not support.
  static ColorProfileTag? _optionalLut(ColorProfileTag? tag) =>
      tag is ColorProfileMBB ? tag : null;

  static void _requireLut(ColorProfileTag tag) {
    if (tag is! ColorProfileMBB) {
      throw UnsupportedProfileException(
        'Tags of type ${tag.type} cannot be used for transforms yet',
      );
    }
  }

  static ColorProfileTransform _createTransformFromTypeAndTag({
    required ColorProfileTransformType type,
    required ColorProfileTag tag,
    required ColorSpaceSignature tagInputSpace,
    required ColorSpaceSignature tagOutputSpace,
    required ColorProfile profile,
    required bool doAdjustPCS,
    required bool isInput,
    required bool srcPCSConversion,
    required bool dstPCSConversion,
    required Float64List? pcsScale,
    required Float64List? pcsOffset,
    required ColorProfileInterpolation interpolation,
    ColorProfileTransformLutType lutType = ColorProfileTransformLutType.color,
    Float64List? previewDestinationScale,
  }) {
    final lut = _forInputSpace(tag as ColorProfileMBB, tagInputSpace);
    // The LUT must connect the colour spaces it is used between, as iccDEV
    // checks in CIccXform3DLut::Begin and CIccXform4DLut::Begin.
    final inputs = switch (type) {
      ColorProfileTransformType.transform3D => 3,
      ColorProfileTransformType.transform4D => 4,
      ColorProfileTransformType.transformND => tagInputSpace.numSamples,
    };
    final outputs = tagOutputSpace.numSamples;
    if (lut.inputChannelCount != inputs ||
        (outputs > 0 && lut.outputChannelCount != outputs)) {
      throw IccFormatException(
        'The ${lut.type} tag has ${lut.inputChannelCount} inputs and '
        '${lut.outputChannelCount} outputs, but connects $tagInputSpace '
        '($inputs values) to $tagOutputSpace ($outputs values)',
      );
    }
    switch (type) {
      case ColorProfileTransformType.transform3D:
        return ColorProfileTransform3DLut.fromTag(
          tag: lut,
          profile: profile,
          doAdjustPCS: doAdjustPCS,
          isInput: isInput,
          pcsOffset: pcsOffset,
          pcsScale: pcsScale,
          interpolation: interpolation,
          lutType: lutType,
          previewDestinationScale: previewDestinationScale,
        );
      case ColorProfileTransformType.transform4D:
        return ColorProfileTransform4DLut.fromTag(
          tag: lut,
          profile: profile,
          doAdjustPCS: doAdjustPCS,
          isInput: isInput,
          pcsOffset: pcsOffset,
          pcsScale: pcsScale,
        );
      case ColorProfileTransformType.transformND:
        return ColorProfileTransformNDLut.fromTag(
          tag: lut,
          profile: profile,
          doAdjustPCS: doAdjustPCS,
          isInput: isInput,
          pcsOffset: pcsOffset,
          pcsScale: pcsScale,
        );
    }
  }

  static ColorProfileTransform _createLutColorTransform({
    required ColorProfile profile,
    required bool isInput,
    required ColorProfileRenderingIntent intent,
    required ColorProfileInterpolation interpolation,
    required bool useD2BTags,
    required bool blackPointCompensation,
  }) {
    const useColorimetricTags = true;
    ColorProfileTag? tag;

    if (isInput) {
      if (useD2BTags) {
        tag = _optionalLut(
          profile.findTag(
            ICCColorProfileTag.icSigDToB0Tag.offsetWithIntent(intent),
          ),
        );
      }
      if (useColorimetricTags && tag == null) {
        tag = profile.findTag(
          ICCColorProfileTag.icSigAToB0Tag.offsetWithIntent(intent),
        );
        tag ??= profile.findTag(ICCColorProfileTag.icSigAToB0Tag);
        tag ??= profile.findTag(ICCColorProfileTag.icSigAToB1Tag);
      }
      if (tag == null && profile.header.version.value < 0x05000000) {
        if (profile.header.resolvedColorSpace ==
            ColorSpaceSignature.icSigRgbData) {
          final params = _begin(
            intent: intent,
            blackPointCompensation: blackPointCompensation,
            useD2BTags: useD2BTags,
            profile: profile,
            hasPerceptualHandling: false,
            isInput: isInput,
          );
          return ColorProfileTransformMatrixTRC.create(
            profile: profile,
            doAdjustPCS: params.adjustPCS,
            isInput: isInput,
            pcsScale: params.pcsScale,
            pcsOffset: params.pcsOffset,
          );
        } else if (profile.header.resolvedColorSpace ==
            ColorSpaceSignature.icSigGrayData) {
          return _createMonochrome(
            profile,
            isInput: isInput,
            intent: intent,
            blackPointCompensation: blackPointCompensation,
            useD2BTags: useD2BTags,
          );
        }
      }
      if (tag == null) {
        throw MissingTagException(
          ICCColorProfileTag.icSigAToB0Tag.offsetWithIntent(intent),
        );
      }
      _requireLut(tag);
      final params = _begin(
        intent: intent,
        blackPointCompensation: blackPointCompensation,
        useD2BTags: useD2BTags,
        profile: profile,
        hasPerceptualHandling: true,
        isInput: isInput,
      );
      final channels = profile.header.resolvedColorSpace.numSamples;
      final transformType = switch (channels) {
        3 => ColorProfileTransformType.transform3D,
        4 => ColorProfileTransformType.transform4D,
        >= 1 && <= 15 => ColorProfileTransformType.transformND,
        _ => throw UnsupportedProfileException(
          'LUT transforms from ${profile.header.resolvedColorSpace} are not '
          'supported',
        ),
      };
      return _createTransformFromTypeAndTag(
        type: transformType,
        tag: tag,
        tagInputSpace: profile.header.resolvedColorSpace,
        tagOutputSpace: resolveColorSpaceSignature(profile.header.pcs),
        profile: profile,
        doAdjustPCS: params.adjustPCS,
        isInput: isInput,
        // TODO these change based on connection
        srcPCSConversion: true,
        dstPCSConversion: true,
        pcsScale: params.pcsScale,
        pcsOffset: params.pcsOffset,
        interpolation: interpolation,
      );
    }
    // Not input
    if (useD2BTags) {
      tag = _optionalLut(
        profile.findTag(
          ICCColorProfileTag.icSigBToD0Tag.offsetWithIntent(intent),
        ),
      );
    }
    if (useColorimetricTags) {
      tag ??= profile.findTag(
        ICCColorProfileTag.icSigBToA0Tag.offsetWithIntent(intent),
      );
      tag ??= profile.findTag(ICCColorProfileTag.icSigBToA0Tag);
    }
    if (tag == null && profile.header.version.value < 0x05000000) {
      if (profile.header.resolvedColorSpace ==
          ColorSpaceSignature.icSigRgbData) {
        final params = _begin(
          intent: intent,
          blackPointCompensation: blackPointCompensation,
          useD2BTags: useD2BTags,
          profile: profile,
          hasPerceptualHandling: false,
          isInput: isInput,
        );
        return ColorProfileTransformMatrixTRC.create(
          profile: profile,
          doAdjustPCS: params.adjustPCS,
          isInput: isInput,
          pcsScale: params.pcsScale,
          pcsOffset: params.pcsOffset,
        );
      } else if (profile.header.resolvedColorSpace ==
          ColorSpaceSignature.icSigGrayData) {
        return _createMonochrome(
          profile,
          isInput: isInput,
          intent: intent,
          blackPointCompensation: blackPointCompensation,
          useD2BTags: useD2BTags,
        );
      }
    }
    if (tag == null) {
      throw MissingTagException(
        ICCColorProfileTag.icSigBToA0Tag.offsetWithIntent(intent),
      );
    }
    _requireLut(tag);
    switch (resolveColorSpaceSignature(profile.header.pcs)) {
      case ColorSpaceSignature.icSigXYZData:
      case ColorSpaceSignature.icSigLabData:
        final params = _begin(
          intent: intent,
          blackPointCompensation: blackPointCompensation,
          useD2BTags: useD2BTags,
          profile: profile,
          hasPerceptualHandling: true,
          isInput: isInput,
        );
        return _createTransformFromTypeAndTag(
          type: ColorProfileTransformType.transform3D,
          tag: tag,
          tagInputSpace: resolveColorSpaceSignature(profile.header.pcs),
          tagOutputSpace: profile.header.resolvedColorSpace,
          profile: profile,
          doAdjustPCS: params.adjustPCS,
          isInput: isInput,
          // TODO resolve
          srcPCSConversion: true,
          dstPCSConversion: true,
          pcsScale: params.pcsScale,
          pcsOffset: params.pcsOffset,
          interpolation: interpolation,
        );
      // ignore: no_default_cases
      default:
        throw UnsupportedProfileException(
          'LUT transforms to ${resolveColorSpaceSignature(profile.header.pcs)} '
          'are not supported',
        );
    }
  }

  static const _icPerceptualRefBlackX = 0.00336;
  static const _icPerceptualRefBlackY = 0.0034731;
  static const _icPerceptualRefBlackZ = 0.00287;
  static const _icPerceptualRefWhiteX = 0.9642;
  static const _icPerceptualRefWhiteY = 1.0000;
  static const _icPerceptualRefWhiteZ = 0.8249;

  static ({bool adjustPCS, Float64List? pcsScale, Float64List? pcsOffset})
  _begin({
    required ColorProfileRenderingIntent intent,
    required ColorProfile profile,
    required bool hasPerceptualHandling,
    required bool isInput,
    required bool blackPointCompensation,
    required bool useD2BTags,
  }) {
    if (blackPointCompensation) {
      // Black point compensation replaces the adjustment of the intent.
      final factors = blackPointCompensationFactors(
        profile,
        isInput: isInput,
        intent: intent,
        useD2BTags: useD2BTags,
      );
      return (
        adjustPCS: true,
        pcsScale: factors.scale,
        pcsOffset: factors.offset,
      );
    }
    var adjustPCS = false;
    Float64List? pcsScale;
    Float64List? pcsOffset;
    if (intent == ColorProfileRenderingIntent.icAbsoluteColorimetric) {
      final absolute = _absoluteScale(profile, isInput: isInput);
      if (absolute != null) {
        return (adjustPCS: true, pcsScale: absolute, pcsOffset: Float64List(3));
      }
    } else if (intent == ColorProfileRenderingIntent.perceptual &&
        (profile.isVersion2 || !hasPerceptualHandling)) {
      final space = resolveColorSpaceSignature(profile.header.pcs);
      if (isSpacePCS(space) &&
          profile.header.resolvedDeviceClass != DeviceClass.abstract) {
        adjustPCS = true;
        pcsScale = Float64List.fromList([
          1 - _icPerceptualRefBlackX / _icPerceptualRefWhiteX,
          1 - _icPerceptualRefBlackY / _icPerceptualRefWhiteY,
          1 - _icPerceptualRefBlackZ / _icPerceptualRefWhiteZ,
        ]);
        pcsOffset = Float64List.fromList([
          _icPerceptualRefBlackX * 32768.0 / 65535.0,
          _icPerceptualRefBlackY * 32768.0 / 65535.0,
          _icPerceptualRefBlackZ * 32768.0 / 65535.0,
        ]);
        if (!isInput) {
          pcsScale[0] = 1 / pcsScale[0];
          pcsScale[1] = 1 / pcsScale[1];
          pcsScale[2] = 1 / pcsScale[2];
          pcsOffset[0] *= -pcsScale[0];
          pcsOffset[1] *= -pcsScale[1];
          pcsOffset[2] *= -pcsScale[2];
        }
      }
    }

    return (adjustPCS: adjustPCS, pcsScale: pcsScale, pcsOffset: pcsOffset);
  }

  /// The PCS white of profiles below version 5, as iccDEV's icD50XYZ.
  static const _d50 = [0.9642, 1.0, 0.8249];

  /// The PCS scale of absolute colorimetric intent, as in iccDEV's
  /// CIccXform::Begin: from the PCS white to the media white point of the
  /// profile, or back for an output transform.
  ///
  /// The PCS white is D50 for profiles below version 5, whatever their
  /// header says, and the header illuminant from version 5
  /// (CIccProfile::getNormIlluminantXYZ). A profile without a media white
  /// point tag uses its header illuminant instead (getMediaWhiteXYZ), which
  /// makes the intent the same as relative colorimetric.
  static Float64List? _absoluteScale(
    ColorProfile profile, {
    required bool isInput,
  }) {
    final tag = profile.findTag(ICCColorProfileTag.icSigMediaWhitePointTag);
    final illuminant = profile.header.illuminant;
    final mediaWhite = tag is ColorProfileXYZTag && tag.xyz.isNotEmpty
        ? tag.xyz[0]
        : illuminant;
    final media = [mediaWhite.x.value, mediaWhite.y.value, mediaWhite.z.value];
    final white = profile.header.version.value < 0x05000000
        ? _d50
        : [illuminant.x.value, illuminant.y.value, illuminant.z.value];
    if (media[0] == white[0] && media[1] == white[1] && media[2] == white[2]) {
      return null;
    }
    if (!isSpacePCS(resolveColorSpaceSignature(profile.header.pcs))) {
      return null;
    }
    final scale = Float64List(3);
    for (var i = 0; i < 3; ++i) {
      if (media[i] == 0 || white[i] == 0) {
        throw const IccFormatException(
          'The media white point and the PCS '
          'illuminant must not be 0 for absolute colorimetric intent',
        );
      }
      scale[i] = isInput ? media[i] / white[i] : white[i] / media[i];
    }
    return scale;
  }

  /// Gets the color space of the transformation's destination.
  ColorSpaceSignature getDestinationColorSpace() {
    switch (lutType) {
      case ColorProfileTransformLutType.gamut:
        return ColorSpaceSignature.icSigGamutData;
      case ColorProfileTransformLutType.preview:
        return resolveColorSpaceSignature(profile.header.pcs);
      case ColorProfileTransformLutType.color:
        break;
    }
    if (isInput) {
      return resolveColorSpaceSignature(profile.header.pcs);
    } else {
      return profile.header.resolvedColorSpace;
    }
  }

  /// Gets the color space of the transformation's source.
  ColorSpaceSignature getSourceColorSpace() {
    if (isInput) {
      return profile.header.resolvedColorSpace;
    } else {
      return resolveColorSpaceSignature(profile.header.pcs);
    }
  }
}

bool isSpacePCS(ColorSpaceSignature signature) {
  return isSpaceColorimetricPCS(signature);
}

bool isSpaceColorimetricPCS(ColorSpaceSignature signature) {
  return signature == ColorSpaceSignature.icSigXYZData ||
      signature == ColorSpaceSignature.icSigLabData;
}
