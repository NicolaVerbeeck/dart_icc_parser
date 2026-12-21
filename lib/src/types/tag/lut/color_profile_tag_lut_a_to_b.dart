import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_matrix.dart';
import 'package:icc_parser/src/types/tag/clut/color_profile_clut.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_mbb.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:meta/meta.dart';

@immutable
class ColorProfileTagLutAToB extends ColorProfileMBB {
  static const _isInputMatrix = false;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigLutAtoBType;

  const ColorProfileTagLutAToB({
    required super.inputChannelCount,
    required super.outputChannelCount,
    required super.aCurves,
    required super.clut,
    required super.matrix,
    required super.bCurves,
    required super.mCurves,
    bool isInputMatrix = _isInputMatrix,
  }) : super(isInputMatrix: isInputMatrix);

  factory ColorProfileTagLutAToB.fromBytes(
    DataStream data, {
    required int size,
  }) {
    return readFromBytes(
      data,
      size: size,
      isInputMatrix: _isInputMatrix,
      type: ColorProfileTagType.icSigLutAtoBType,
    );
  }

  @protected
  static ColorProfileTagLutAToB readFromBytes(
    DataStream data, {
    required int size,
    required bool isInputMatrix,
    required ColorProfileTagType type,
  }) {
    final start = data.position;
    final end = start + size;
    final signature = data.readUnsigned32Number();
    if (signature.value != type.code) {
      throw InvalidSignatureException(
        expected: type.code,
        got: signature.value,
      );
    }

    // 4 reserved bytes
    data.skip(4);

    final inputChannelCount = data.readUnsigned8Number();
    final outputChannelCount = data.readUnsigned8Number();
    // 2 reserved bytes
    data.skip(2);

    final offsetToFirstBCurve = data.readUnsigned32Number().value;
    final offsetToMatrix = data.readUnsigned32Number().value;
    final offsetToFirstMCurve = data.readUnsigned32Number().value;
    final offsetToCLUT = data.readUnsigned32Number().value;
    final offsetToFirstACurve = data.readUnsigned32Number().value;

    if (inputChannelCount.value < 1 ||
        inputChannelCount.value > 15 ||
        outputChannelCount.value < 1 ||
        outputChannelCount.value > 15) {
      throw IccFormatException(
        'A LUT has 1 to 15 inputs and outputs, not '
        '${inputChannelCount.value} and ${outputChannelCount.value}',
        offset: start,
      );
    }
    for (final offset in [
      offsetToFirstBCurve,
      offsetToMatrix,
      offsetToFirstMCurve,
      offsetToCLUT,
      offsetToFirstACurve,
    ]) {
      if (offset != 0 && (offset < 32 || offset >= size)) {
        throw IccFormatException(
          'Element offset $offset lies outside the $size bytes of the tag',
          offset: start,
        );
      }
    }

    List<ColorProfileCurve>? bCurves;
    List<ColorProfileCurve>? mCurves;
    List<ColorProfileCurve>? aCurves;
    ColorProfileMatrix? matrix;
    ColorProfileCLUT? clut;

    if (offsetToFirstBCurve != 0) {
      data.seek(start + offsetToFirstBCurve);
      bCurves = _readCurves(
        data,
        end: end,
        alignment: offsetToFirstBCurve,
        channelCount: isInputMatrix
            ? inputChannelCount.value
            : outputChannelCount.value,
      );
    }
    if (offsetToMatrix != 0) {
      // Load matrix
      data.seek(start + offsetToMatrix);
      matrix = ColorProfileMatrix.fromBytes(data);
    }
    if (offsetToFirstMCurve != 0) {
      data.seek(start + offsetToFirstMCurve);
      mCurves = _readCurves(
        data,
        end: end,
        alignment: offsetToFirstMCurve,
        channelCount: isInputMatrix
            ? inputChannelCount.value
            : outputChannelCount.value,
      );
    }
    if (offsetToCLUT != 0) {
      data.seek(start + offsetToCLUT);
      clut = ColorProfileCLUT.fromBytesWithHeader(
        data,
        inputChannelCount: inputChannelCount.value,
        outputChannelCount: outputChannelCount.value,
      );
    }
    if (offsetToFirstACurve != 0) {
      // Load a curves
      data.seek(start + offsetToFirstACurve);
      aCurves = _readCurves(
        data,
        end: end,
        alignment: offsetToFirstACurve,
        channelCount: !isInputMatrix
            ? inputChannelCount.value
            : outputChannelCount.value,
      );
    }

    return ColorProfileTagLutAToB(
      inputChannelCount: inputChannelCount.value,
      outputChannelCount: outputChannelCount.value,
      aCurves: aCurves,
      clut: clut,
      matrix: matrix,
      bCurves: bCurves,
      mCurves: mCurves,
    );
  }

  /// Reads [channelCount] curves. Each curve starts on a 4 byte boundary,
  /// counted like [alignment], the offset of the first curve in the tag.
  static List<ColorProfileCurve>? _readCurves(
    DataStream data, {
    required int end,
    required int channelCount,
    required int alignment,
  }) {
    if (channelCount == 0) return null;

    return List<ColorProfileCurve>.generate(channelCount, (i) {
      final curve = ColorProfileCurve.fromBytes(
        data,
        size: end - data.position,
      );
      if (i + 1 < channelCount) {
        data.sync32(alignment);
      }
      return curve;
    });
  }
}
