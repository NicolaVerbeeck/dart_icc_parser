import 'dart:math' as math;
import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_cmm.dart';
import 'package:icc_parser/src/cmm/color_profile_transform.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_matrix.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_mbb.dart';
import 'package:meta/meta.dart';

/// A LUT transform with 1, 2 or 5 to 15 inputs, as iccDEV's
/// CIccXformNDLut. Its CLUT is interpolated multilinearly.
@immutable
final class ColorProfileTransformNDLut extends ColorProfileTransform {
  /// The LUT tag.
  final ColorProfileMBB tag;

  /// The curves of [tag] that are not identity, or null.
  final List<ColorProfileCurve>? aCurves;

  /// See [aCurves].
  final List<ColorProfileCurve>? bCurves;

  /// See [aCurves].
  final List<ColorProfileCurve>? mCurves;

  /// The matrix of [tag] if it is not identity, or null.
  final ColorProfileMatrix? matrix;

  /// Creates the transform. Use [ColorProfileTransformNDLut.fromTag].
  const ColorProfileTransformNDLut({
    required this.tag,
    required this.aCurves,
    required this.bCurves,
    required this.mCurves,
    required this.matrix,
    required super.profile,
    required super.doAdjustPCS,
    required super.isInput,
    required super.pcsScale,
    required super.pcsOffset,
  });

  /// Creates the transform for [tag].
  factory ColorProfileTransformNDLut.fromTag({
    required ColorProfileMBB tag,
    required ColorProfile profile,
    required bool doAdjustPCS,
    required bool isInput,
    required Float64List? pcsScale,
    required Float64List? pcsOffset,
  }) {
    List<ColorProfileCurve>? used(List<ColorProfileCurve>? curves) =>
        curves == null || curves.every((c) => c.isIdentity) ? null : curves;
    final matrix = tag.matrix;
    return ColorProfileTransformNDLut(
      tag: tag,
      aCurves: used(tag.aCurves),
      bCurves: used(tag.bCurves),
      mCurves: used(tag.mCurves),
      matrix: matrix == null || matrix.isIdentity ? null : matrix,
      profile: profile,
      doAdjustPCS: doAdjustPCS,
      isInput: isInput,
      pcsScale: pcsScale,
      pcsOffset: pcsOffset,
    );
  }

  @override
  Float64List apply(Float64List source, ColorProfileTransformationStep step) {
    final sourcePixel = checkSourceAbsolute(source, step);
    final inputs = tag.inputChannelCount;
    final outputs = tag.outputChannelCount;
    final pixel = Float64List(math.max(math.max(inputs, outputs), 3))
      ..setRange(0, inputs, sourcePixel);

    void curves(List<ColorProfileCurve>? list, int count) {
      if (list == null) return;
      for (var i = 0; i < count; ++i) {
        pixel[i] = list[i].apply(pixel[i]);
      }
    }

    void clut() {
      final table = tag.clut;
      if (table != null) {
        final result = table.interpolateNd(pixel);
        pixel.setRange(0, result.length, result);
      }
    }

    if (tag.isInputMatrix) {
      // lut8, lut16 and lutBtoA: B curves, CLUT, A curves. With other than
      // 3 inputs there is no matrix on the input side.
      curves(bCurves, inputs);
      clut();
      curves(aCurves, outputs);
    } else {
      // lutAtoB: A curves, CLUT, M curves, matrix, B curves.
      curves(aCurves, inputs);
      clut();
      curves(mCurves, outputs);
      matrix?.apply(pixel);
      curves(bCurves, outputs);
    }

    return checkDestinationAbsolute(
      Float64List.sublistView(pixel, 0, outputs),
      step,
    );
  }

  @override
  bool get useLegacyPCS => tag.useLegacyPCS;
}
