import 'package:icc_parser/src/types/matrix3x3.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';

class MatrixCannotBeInvertedException implements Exception {
  final Matrix3x3 matrix;

  MatrixCannotBeInvertedException(this.matrix);

  @override
  String toString() {
    return "Matrix can't be inverted: $matrix";
  }
}

class MissingTagException implements Exception {
  final ICCColorProfileTag tag;

  MissingTagException(this.tag);

  @override
  String toString() {
    return "Missing required tag: $tag";
  }
}

class BadSpaceLinkException implements Exception {
  const BadSpaceLinkException();

  @override
  String toString() {
    return "Bad space link";
  }
}

class InvalidSignatureException implements Exception {
  final int expected;
  final int got;

  const InvalidSignatureException({required this.expected, required this.got});

  @override
  String toString() {
    return "Invalid signature: expected $expected, got $got";
  }
}

/// Thrown when the bytes of a profile are malformed: a value is out of range,
/// or a count, size or offset does not fit in the data.
class IccFormatException implements FormatException {
  @override
  final String message;

  /// Position in the profile where the problem was found, if known.
  @override
  final int? offset;

  /// Creates an exception with a [message] and an optional byte [offset].
  const IccFormatException(this.message, {this.offset});

  @override
  Object? get source => null;

  @override
  String toString() =>
      'IccFormatException: $message${offset == null ? '' : ' (at byte $offset)'}';
}

/// Thrown when a profile is valid but uses something this library does not
/// support yet, such as a tag type or a colour space.
class UnsupportedProfileException implements Exception {
  /// What is not supported.
  final String message;

  /// Creates an exception with a [message].
  const UnsupportedProfileException(this.message);

  @override
  String toString() => 'UnsupportedProfileException: $message';
}
