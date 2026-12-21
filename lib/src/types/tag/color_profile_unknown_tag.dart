import 'dart:typed_data';

import 'package:icc_parser/src/types/color_profile_primitives.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:meta/meta.dart';

/// A tag of a type this library does not parse. Its bytes are kept as they
/// are, so a caller can still read them.
@immutable
final class ColorProfileUnknownTag implements ColorProfileTag {
  /// The type signature of the tag, its first 4 bytes.
  final int typeSignature;

  /// The bytes of the tag, starting with its type signature. A view on the
  /// profile's data, not a copy.
  final Uint8List data;

  /// Creates an unknown tag.
  const ColorProfileUnknownTag(this.typeSignature, this.data);

  /// The type of the tag, or [ColorProfileTagType.unknown] if this library
  /// does not know the signature at all.
  @override
  ColorProfileTagType get type =>
      tagTypeFromInt(Unsigned32Number(typeSignature)) ??
      ColorProfileTagType.unknown;
}
