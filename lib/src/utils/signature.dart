/// Formats a four character signature such as `0x6D667432` as `'mft2'`, or
/// as hexadecimal when it is not printable ASCII.
String signatureToString(int signature) {
  final codes = [
    for (var shift = 24; shift >= 0; shift -= 8) (signature >> shift) & 0xFF,
  ];
  if (codes.every((c) => c >= 0x20 && c < 0x7F)) {
    return "'${String.fromCharCodes(codes)}'";
  }
  return '0x${signature.toRadixString(16).padLeft(8, '0')}';
}
