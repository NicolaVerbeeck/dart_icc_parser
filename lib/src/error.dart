/// Thrown when a tag's type signature is not the one its parser reads.
class InvalidSignatureException implements Exception {
  /// The signature expected.
  final int expected;

  /// The signature found.
  final int got;

  /// Creates the exception.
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
