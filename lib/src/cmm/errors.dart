import 'package:icc_parser/src/cmm/matrix3x3.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';

/// Thrown when a matrix/TRC profile is used from the PCS but its colorant
/// matrix cannot be inverted.
class MatrixCannotBeInvertedException implements Exception {
  /// The matrix.
  final Matrix3x3 matrix;

  /// Creates the exception for [matrix].
  MatrixCannotBeInvertedException(this.matrix);

  @override
  String toString() {
    return "Matrix can't be inverted: $matrix";
  }
}

/// Thrown when a profile lacks a tag the transform needs, such as the
/// colorant tags of a matrix/TRC profile.
class MissingTagException implements Exception {
  /// The missing tag.
  final ICCColorProfileTag tag;

  /// Creates the exception for [tag].
  MissingTagException(this.tag);

  @override
  String toString() {
    return "Missing required tag: $tag";
  }
}

/// Thrown when two transforms of a chain do not connect: the colour space
/// one gives is not the one the next takes, or a profile cannot be used in
/// the direction asked.
class BadSpaceLinkException implements Exception {
  /// Creates the exception.
  const BadSpaceLinkException();

  @override
  String toString() {
    return "Bad space link";
  }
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
