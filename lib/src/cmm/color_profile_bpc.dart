import 'dart:math' as math;
import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_enums.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';

// Black point compensation, ported from iccDEV's CIccApplyBPC
// (IccApplyBPC.cpp): the black point of the profile maps to the perceptual
// reference black (input transforms), or the reference black maps to it
// (output transforms), with a scale and offset in XYZ.

const _refBlackY = 0.0034731;
const _refWhite = [0.9642, 1.0, 0.8249];
const _d50 = [0.9642, 1.0, 0.8249];

/// The colour spaces whose black is every colorant at its maximum.
const _inkSpaces = {
  ColorSpaceSignature.icSigCmykData,
  ColorSpaceSignature.icSigCmyData,
  ColorSpaceSignature.icSig2colorData,
  ColorSpaceSignature.icSig3colorData,
  ColorSpaceSignature.icSig4colorData,
  ColorSpaceSignature.icSig5colorData,
  ColorSpaceSignature.icSig6colorData,
  ColorSpaceSignature.icSig7colorData,
  ColorSpaceSignature.icSig8colorData,
  ColorSpaceSignature.icSig9colorData,
  ColorSpaceSignature.icSig10colorData,
  ColorSpaceSignature.icSig11colorData,
  ColorSpaceSignature.icSig12colorData,
  ColorSpaceSignature.icSig13colorData,
  ColorSpaceSignature.icSig14colorData,
  ColorSpaceSignature.icSig15colorData,
};

/// The PCS scale and offset of black point compensation for [profile] used
/// in the given direction and intent, as iccDEV's CIccApplyBPC::CalcFactors.
///
/// Throws an [UnsupportedProfileException] when it does not apply: with
/// absolute colorimetric intent, for device links, abstract and named colour
/// profiles, a PCS other than XYZ or Lab, or when no black point is found.
({Float64List scale, Float64List offset}) blackPointCompensationFactors(
  ColorProfile profile, {
  required bool isInput,
  required ColorProfileRenderingIntent intent,
  required bool useD2BTags,
}) {
  final pcs = resolveColorSpaceSignature(profile.header.pcs);
  final deviceClass = profile.header.resolvedDeviceClass;
  if (intent == ColorProfileRenderingIntent.icAbsoluteColorimetric ||
      (pcs != ColorSpaceSignature.icSigXYZData &&
          pcs != ColorSpaceSignature.icSigLabData) ||
      deviceClass == DeviceClass.link ||
      deviceClass == DeviceClass.abstract ||
      deviceClass == DeviceClass.namedColor) {
    throw UnsupportedProfileException(
      'Black point compensation does not apply to this profile '
      '($deviceClass, $pcs) in $intent',
    );
  }
  final context = _Bpc(profile, pcs, useD2BTags);
  final black = isInput
      ? context.sourceBlackPoint(intent)
      : context.destinationBlackPoint(intent);
  if (black == null) {
    throw const UnsupportedProfileException(
      'Black point compensation could not find the black point',
    );
  }

  final s = isInput
      ? (1 - _refBlackY) / (1 - black[1])
      : (1 - black[1]) / (1 - _refBlackY);
  final offset = Float64List.fromList([
    for (var i = 0; i < 3; ++i) (1 - s) * _refWhite[i],
  ]);
  ColorProfilePCSUtils.icXyzToPcs(offset);
  return (scale: Float64List.fromList([s, s, s]), offset: offset);
}

class _Bpc {
  final ColorProfile profile;
  final ColorSpaceSignature pcs;
  final bool useD2BTags;
  final cmm = ColorProfileCmm();

  _Bpc(this.profile, this.pcs, this.useD2BTags);

  /// Converts CIELAB to a PCS value in the encoding of the API.
  Float64List labToPcs(List<double> lab) {
    if (pcs == ColorSpaceSignature.icSigLabData) {
      return Float64List.fromList([
        lab[0] / 100,
        (lab[1] + 128) / 255,
        (lab[2] + 128) / 255,
      ]);
    }
    return labToXyz(lab);
  }

  /// Converts a PCS value in the encoding of the API to CIELAB.
  Float64List pcsToLab(List<double> value) {
    if (pcs == ColorSpaceSignature.icSigLabData) {
      return Float64List.fromList([
        value[0] * 100,
        value[1] * 255 - 128,
        value[2] * 255 - 128,
      ]);
    }
    return xyzToLab(value);
  }

  static Float64List labToXyz(List<double> lab) {
    final xyz = Float64List(3);
    ColorProfilePCSUtils.icLabToXYZ(
      xyz,
      lab: Float64List.fromList(lab),
      whiteXYZ: Float64List.fromList(_d50),
    );
    return xyz;
  }

  static Float64List xyzToLab(List<double> xyz) {
    final lab = Float64List(3);
    ColorProfilePCSUtils.icXYZtoLab(
      lab,
      xyz: Float64List.fromList(xyz),
      whiteXYZ: Float64List.fromList(_d50),
    );
    return lab;
  }

  List<ColorProfileTransformationStep> chain({
    required bool sourceIsPcs,
    required List<ColorProfileRenderingIntent> intents,
  }) => cmm.buildTransformationsFromProfiles(
    List.filled(intents.length, profile),
    intents: intents,
    useD2BTags: useD2BTags,
    sourceIsPcs: sourceIsPcs,
  );

  /// The black point of the profile used as a source, in XYZ, as
  /// CIccApplyBPC::calcSrcBlackPoint.
  Float64List? sourceBlackPoint(ColorProfileRenderingIntent intent) {
    final space = profile.header.resolvedColorSpace;
    final Float64List device;
    if (space == ColorSpaceSignature.icSigCmykData &&
        profile.header.resolvedDeviceClass == DeviceClass.output) {
      // The black ink of a printer: the PCS black through its perceptual
      // output side.
      device = cmm.apply(
        chain(
          sourceIsPcs: true,
          intents: [ColorProfileRenderingIntent.perceptual],
        ),
        labToPcs([0, 0, 0]),
      );
    } else {
      final samples = space.numSamples;
      device = switch (space) {
        ColorSpaceSignature.icSigRgbData => Float64List(3),
        ColorSpaceSignature.icSigGrayData => Float64List(1),
        _ when _inkSpaces.contains(space) => Float64List(
          samples,
        )..fillRange(0, samples, 1),
        _ => Float64List(0),
      };
      if (device.isEmpty) return null;
    }

    final lab = pcsToLab(
      cmm.apply(chain(sourceIsPcs: false, intents: [intent]), device),
    );
    if (space == ColorSpaceSignature.icSigCmykData) {
      lab[1] = 0;
      lab[2] = 0;
    }
    if (lab[0] > 50) lab[0] = 50;
    return labToXyz(lab);
  }

  /// The black point of the profile used as a destination, in XYZ, as
  /// CIccApplyBPC::calcDstBlackPoint: estimated from a round trip through
  /// the profile.
  Float64List? destinationBlackPoint(ColorProfileRenderingIntent intent) {
    final space = profile.header.resolvedColorSpace;
    if (profile.findTag(ICCColorProfileTag.icSigBToA0Tag) == null ||
        (space != ColorSpaceSignature.icSigGrayData &&
            space != ColorSpaceSignature.icSigRgbData &&
            space != ColorSpaceSignature.icSigCmykData)) {
      return sourceBlackPoint(intent);
    }
    // PCS to device in the intent, then device to PCS in relative intent.
    final roundTrip = chain(
      sourceIsPcs: true,
      intents: [intent, ColorProfileRenderingIntent.icRelativeColorimetric],
    );
    double roundTripL(double l, double a, double b) =>
        pcsToLab(cmm.apply(roundTrip, labToPcs([l, a, b])))[0];

    final minL = roundTripL(0, 0, 0);
    final maxL = roundTripL(100, 0, 0);
    if (maxL <= minL) return null;

    var initial = Float64List(3);
    var straightMidRange = false;
    if (intent == ColorProfileRenderingIntent.icRelativeColorimetric) {
      final source = sourceBlackPoint(intent);
      if (source == null) return null;
      initial = xyzToLab(source);
      straightMidRange = true;
      for (var l = 0.0; l < 100.1; l += 1) {
        final roundTrip = roundTripL(l, initial[1], initial[2]);
        if (roundTrip > minL + 0.2 * (maxL - minL) &&
            (roundTrip - l).abs() > 4) {
          straightMidRange = false;
          break;
        }
      }
    }
    if (straightMidRange) return labToXyz(initial);

    final relative =
        intent == ColorProfileRenderingIntent.icRelativeColorimetric;
    final lo = relative ? 0.1 : 0.03;
    final hi = relative ? 0.5 : 0.25;
    final x = <double>[];
    final y = <double>[];
    for (var i = 0; i <= 100; ++i) {
      final value =
          (roundTripL(i.toDouble(), initial[1], initial[2]) - minL) /
          (maxL - minL);
      if (value >= lo && value < hi) {
        x.add(i.toDouble());
        y.add(value);
      }
    }
    if (x.isEmpty) return null;
    final l = math.max(0.0, _quadraticVertex(x, y));
    return labToXyz([l, initial[1], initial[2]]);
  }
}

/// The x where a least squares quadratic through the points reaches 0, as
/// iccDEV's CIccApplyBPC::calcQuadraticVertex; 0 if there is none.
double _quadraticVertex(List<double> x, List<double> y) {
  final n = x.length;
  if (n <= 2) return 0;
  double sum(int j, int k) {
    var total = 0.0;
    for (var i = 0; i < n; ++i) {
      total += math.pow(x[i], j) * math.pow(y[i], k);
    }
    return total;
  }

  final s00 = n.toDouble();
  final s10 = sum(1, 0);
  final s20 = sum(2, 0);
  final s30 = sum(3, 0);
  final s40 = sum(4, 0);
  final s01 = sum(0, 1);
  final s11 = sum(1, 1);
  final s21 = sum(2, 1);
  final denominator =
      s00 * s20 * s40 -
      s10 * s10 * s40 -
      s00 * s30 * s30 +
      2 * s10 * s20 * s30 -
      s20 * s20 * s20;
  if (denominator == 0) return 0;
  final t =
      (s01 * s10 * s30 -
          s11 * s00 * s30 -
          s01 * s20 * s20 +
          s11 * s10 * s20 +
          s21 * s00 * s20 -
          s21 * s10 * s10) /
      denominator;
  final u =
      (s11 * s00 * s40 -
          s01 * s10 * s40 +
          s01 * s20 * s30 -
          s21 * s00 * s30 -
          s11 * s20 * s20 +
          s21 * s10 * s20) /
      denominator;
  final c =
      (s01 * s20 * s40 -
          s11 * s10 * s40 -
          s01 * s30 * s30 +
          s11 * s20 * s30 +
          s21 * s10 * s30 -
          s21 * s20 * s20) /
      denominator;
  if (t == 0 || !t.isFinite) return 0;
  final discriminant = u * u - 4 * t * c;
  if (discriminant < 0 || !discriminant.isFinite) return 0;
  return (-u + math.sqrt(discriminant)) / (2 * t);
}
