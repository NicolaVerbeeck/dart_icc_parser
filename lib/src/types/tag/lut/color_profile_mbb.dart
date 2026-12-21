import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_matrix.dart';
import 'package:icc_parser/src/types/tag/clut/color_profile_clut.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:meta/meta.dart';

/// Multi-dimensional Black Box (MBB) base class for lut8, lut16,
/// lutA2B and lutB2A tag types.
@immutable
abstract class ColorProfileMBB implements ColorProfileTag {
  const ColorProfileMBB({
    required this.inputChannelCount,
    required this.outputChannelCount,
    required this.isInputMatrix,
    required this.aCurves,
    required this.clut,
    required this.matrix,
    required this.bCurves,
    required this.mCurves,
  });

  final int inputChannelCount;
  final int outputChannelCount;
  final bool isInputMatrix;

  bool get isInputB => isInputMatrix;

  bool get useLegacyPCS => false;

  final List<ColorProfileCurve>? aCurves;
  final ColorProfileCLUT? clut;
  final ColorProfileMatrix? matrix;
  final List<ColorProfileCurve>? bCurves;
  final List<ColorProfileCurve>? mCurves;
}

/// Checks the channel and grid counts of a lut8 or lut16 tag.
void checkLutChannels(DataStream data, int inputs, int outputs, int grid) {
  if (inputs < 1 || inputs > 15 || outputs < 1 || outputs > 15) {
    throw IccFormatException(
      'A LUT has 1 to 15 inputs and outputs, not $inputs and $outputs',
      offset: data.position,
    );
  }
  if (grid < 2) {
    throw IccFormatException(
      'A LUT needs at least 2 grid points, not $grid',
      offset: data.position,
    );
  }
}
