import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_matrix.dart';
import 'package:icc_parser/src/types/tag/clut/color_profile_clut.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_tag_curve.dart';
import 'package:icc_parser/src/types/tag/lut/color_profile_mbb.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:icc_parser/src/utils/list_utils.dart';
import 'package:meta/meta.dart';

@immutable
final class ColorProfileTagLut16 extends ColorProfileMBB {
  final Float64List xyzMatrix;

  @override
  ColorProfileCLUT get clut => super.clut!;

  @override
  bool get useLegacyPCS => true;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigLut16Type;

  const ColorProfileTagLut16({
    required super.inputChannelCount,
    required super.outputChannelCount,
    required super.aCurves,
    required super.bCurves,
    required super.clut,
    required this.xyzMatrix,
    ColorProfileMatrix? matrix,
    List<ColorProfileCurve>? mCurves,
  }) : super(isInputMatrix: true, mCurves: mCurves, matrix: matrix);

  /// Returns this tag set up for XYZ input. The matrix of a lut16 tag
  /// applies to XYZ input only, before the input tables: matrix, input
  /// tables, CLUT, output tables. The input tables therefore move behind the
  /// matrix, as M curves, as iccDEV does in CIccTagLut16::SetColorSpaces.
  ColorProfileTagLut16 withXyzInput() {
    return ColorProfileTagLut16(
      inputChannelCount: inputChannelCount,
      outputChannelCount: outputChannelCount,
      aCurves: aCurves,
      bCurves: null,
      mCurves: bCurves,
      matrix: ColorProfileMatrix.withoutOffsets(xyzMatrix),
      clut: clut,
      xyzMatrix: xyzMatrix,
    );
  }

  factory ColorProfileTagLut16.fromBytes(DataStream data) {
    final signature = data.readUnsigned32Number();
    if (signature.value != 0x6D667432) {
      throw InvalidSignatureException(
        expected: 0x6D667432,
        got: signature.value,
      );
    }
    // 4 reserved bytes
    data.skip(4);
    final inputChannelCount = data.readUnsigned8Number();
    final outputChannelCount = data.readUnsigned8Number();
    final clutPoints = data.readUnsigned8Number();
    // 1 reserved byte
    data.skip(1);

    final xyzMatrix = generateFloat64List(
      9,
      (_) => data.readSigned15Fixed16Number().value,
    );

    final inputTableEntriesCount = data.readUnsigned16Number();
    final outputTableEntriesCount = data.readUnsigned16Number();
    checkLutChannels(
      data,
      inputChannelCount.value,
      outputChannelCount.value,
      clutPoints.value,
    );
    for (final entries in [
      inputTableEntriesCount.value,
      outputTableEntriesCount.value,
    ]) {
      if (entries < 2 || entries > 4096) {
        throw IccFormatException(
          'lut16 tables have 2 to 4096 entries, not $entries',
          offset: data.position,
        );
      }
    }

    final bCurves = List<ColorProfileCurve>.generate(
      inputChannelCount.value,
      (_) => ColorProfileTagCurve.fromBytesWithSize(
        data,
        inputTableEntriesCount.value,
        entrySize: 2,
      ),
    );

    final clut = ColorProfileCLUT.fromBytes(
      data,
      numGridPoints: clutPoints.value,
      inputChannelCount: inputChannelCount.value,
      outputChannelCount: outputChannelCount.value,
      precision: 2,
    );

    final aCurves = List<ColorProfileCurve>.generate(
      outputChannelCount.value,
      (_) => ColorProfileTagCurve.fromBytesWithSize(
        data,
        outputTableEntriesCount.value,
        entrySize: 2,
      ),
    );

    return ColorProfileTagLut16(
      inputChannelCount: inputChannelCount.value,
      outputChannelCount: outputChannelCount.value,
      aCurves: aCurves,
      bCurves: bCurves,
      clut: clut,
      xyzMatrix: xyzMatrix,
    );
  }
}
