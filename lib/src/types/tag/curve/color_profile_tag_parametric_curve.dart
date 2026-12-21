import 'dart:math';
import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/types/tag/curve/color_profile_curve.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:icc_parser/src/utils/list_utils.dart';
import 'package:icc_parser/src/utils/num_utils.dart';
import 'package:meta/meta.dart';

@immutable
final class ColorProfileTagParametricCurve extends ColorProfileCurve {
  final int functionType;
  final int numberOfParameters;
  final Float64List dParam;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigParametricCurveType;

  const ColorProfileTagParametricCurve({
    required this.functionType,
    required this.numberOfParameters,
    required this.dParam,
  });

  factory ColorProfileTagParametricCurve.fromBytes(
    DataStream data, {
    required int size,
  }) {
    final signature = data.readUnsigned32Number().value;
    if (signature != ColorProfileTagType.icSigParametricCurveType.code) {
      throw InvalidSignatureException(
        expected: ColorProfileTagType.icSigParametricCurveType.code,
        got: signature,
      );
    }

    // 12 is the size of the header, 4 the size of each parameter.
    if (size < 12) {
      throw IccFormatException(
        'A parametric curve has at least 12 bytes, not $size',
        offset: data.position,
      );
    }
    data.skip(4);
    final functionType = data.readUnsigned16Number().value;
    data.skip(2);

    // Unknown function types take every parameter that fits, as iccDEV does.
    final fallBack = (size - 12) ~/ 4;

    final numberOfParameters = _numberOfParametersForFunction(
      functionType,
      fallBack,
    );
    if (numberOfParameters > 2048 || 12 + numberOfParameters * 4 > size) {
      throw IccFormatException(
        'Parametric curve of type $functionType needs '
        '$numberOfParameters parameters, which do not fit in $size bytes',
        offset: data.position,
      );
    }
    final dParam = generateFloat64List(
      numberOfParameters,
      (_) => data.readSigned15Fixed16Number().value,
    );

    return ColorProfileTagParametricCurve(
      functionType: functionType,
      numberOfParameters: numberOfParameters,
      dParam: dParam,
    );
  }

  @override
  double apply(double value) {
    switch (functionType) {
      case 0:
        return _pow(value, dParam[0]);
      case 1:
        final a = dParam[1];
        final b = dParam[2];
        if (a == 0) return 0;
        if (value >= -b / a) {
          return _pow(value * a + b, dParam[0]);
        }
        return 0;
      case 2:
        final a = dParam[1];
        final b = dParam[2];
        if (a == 0) return dParam[3];
        if (value >= -b / a) {
          return _pow(value * a + b, dParam[0]) + dParam[3];
        }
        return dParam[3];
      case 3:
        if (value >= dParam[4]) {
          return _pow(value * dParam[1] + dParam[2], dParam[0]);
        }
        return dParam[3] * value;
      case 4:
        if (value >= dParam[4]) {
          return _pow(value * dParam[1] + dParam[2], dParam[0]) + dParam[5];
        }
        return dParam[3] * value + dParam[6];
      default:
        return value;
    }
  }

  /// [base] to the power [gamma], with a negative base under a fractional
  /// exponent counted as zero instead of giving NaN (iccDEV's
  /// icParametricPow). An integer exponent keeps negative values: a gamma of
  /// 1 is how extended-range linear data passes a curve.
  static double _pow(double base, double gamma) {
    final b = base < 0 && gamma != gamma.floorToDouble() ? 0.0 : base;
    return pow(b, gamma).toDouble();
  }

  static int _numberOfParametersForFunction(int functionType, int fallBack) {
    var numberOfParameters = fallBack;
    switch (functionType) {
      case 0:
        numberOfParameters = 1;
      case 1:
        numberOfParameters = 3;
      case 2:
        numberOfParameters = 4;
      case 3:
        numberOfParameters = 5;
      case 4:
        numberOfParameters = 7;
    }
    return numberOfParameters;
  }

  @override
  bool get isIdentity {
    switch (functionType) {
      case 0:
        return isUnity(dParam[0]);
      case 1:
      case 2:
      case 3:
      case 4:
        return false;
      default:
        return true;
    }
  }
}
