import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:icc_parser/src/cmm/enums.dart';
import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/color_profile_tag_table.dart';
import 'package:icc_parser/src/types/tag/basic/color_profile_basic_tags.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:icc_parser/src/utils/signature.dart';
import 'package:meta/meta.dart';

/// A color profile.
///
/// Note: Color profiles hold on the the [stream] that was used to create them
/// to support lazy loading the right data when creating transformations
@immutable
class ColorProfile {
  /// The stream that was used to create this color profile.
  final DataStream stream;

  /// The header of the color profile.
  final ColorProfileHeader header;

  /// The tag table of the color profile
  final ColorProfileTagTable tagTable;

  /// Creates a new color profile.
  const ColorProfile(this.stream, this.header, this.tagTable);

  /// Creates a new color profile by parsing it from the given [stream].
  ///
  /// Note: [stream] is retained by the created color profile.
  ///
  /// Throws an [IccFormatException] when the data is not an ICC profile or
  /// its tag table does not fit in it.
  factory ColorProfile.fromBytes(DataStream stream) {
    if (stream.length < 132) {
      throw IccFormatException(
        'An ICC profile has at least 132 bytes, not ${stream.length}',
      );
    }
    final header = ColorProfileHeader.fromBytes(stream);
    if (header.signature.value != _profileSignature) {
      throw IccFormatException(
        "Not an ICC profile: the file signature is "
        "${signatureToString(header.signature.value)}, not 'acsp'",
        offset: 36,
      );
    }
    stream.seek(128); // Total header size is 128 bytes
    final tagTable = ColorProfileTagTable.fromBytes(stream);

    return ColorProfile(stream, header, tagTable);
  }

  /// 'acsp', the signature at byte 36 of every ICC profile.
  static const _profileSignature = 0x61637370;

  /// The PCS white of profiles below version 5, as iccDEV's icD50XYZ.
  static const _d50 = [0.9642, 1.0, 0.8249];

  /// Gets the X, Y and Z of the illuminant of the PCS.
  ///
  /// This is D50 for profiles below version 5, whatever their header says,
  /// as in iccDEV's CIccProfile::getNormIlluminantXYZ: exactly 0.9642, 1 and
  /// 0.8249, not the s15Fixed16 numbers a header stores for them, and a
  /// header illuminant that is not D50 does not change the conversion. From
  /// version 5 it is the header illuminant.
  List<double> getNormIlluminantXYZ() {
    if (header.version.value < 0x05000000) return _d50;
    final illuminant = header.illuminant;
    return [illuminant.x.value, illuminant.y.value, illuminant.z.value];
  }

  @override
  String toString() {
    return 'ICCProfile{header: $header, tagTable: $tagTable}';
  }

  /// Gets and parses the tag with the given [tag] code.
  ///
  /// Returns `null` if the profile has no such tag. A tag of a type this
  /// library does not parse comes back as a `ColorProfileUnknownTag` holding
  /// its bytes. Throws an [IccFormatException] if the tag is malformed.
  ColorProfileTag? findTag(ICCColorProfileTag tag) {
    final entry = tagTable.tags.firstWhereOrNull(
      (element) => element.signature.value == tag.code,
    );
    if (entry == null) return null;

    return entry.read(stream);
  }

  /// The profile description ('desc' tag), in English if the profile has
  /// several languages, or null.
  String? get description =>
      _text(findTag(ICCColorProfileTag.icSigProfileDescriptionTag));

  /// The copyright text ('cprt' tag), or null.
  String? get copyright => _text(findTag(ICCColorProfileTag.icSigCopyrightTag));

  static String? _text(ColorProfileTag? tag) => switch (tag) {
    final ColorProfileTextDescriptionTag t => t.text,
    final ColorProfileMultiLocalizedUnicodeTag t => t.textFor(),
    final ColorProfileTextTag t => t.text,
    _ => null,
  };

  /// Returns if this profile is version 2 or not.
  bool get isVersion2 => header.version.value < 0x04000000;

  /// Returns the illuminant of this profile.
  ColorProfileIlluminant get illuminant => ColorProfileIlluminant.illuminantD50;

  /// Returns the observer of this profile.
  ColorProfileStandardObserver get pccObserver =>
      ColorProfileStandardObserver.standardObserver1931TwoDegrees;

  /// Writes the profile to a byte array.
  Uint8List write() {
    var size = 128 + 4 + tagTable.length * 12;
    for (final tag in tagTable.tags) {
      size += tag.elementSize.value;
    }
    final data = ByteData(size);
    header.toBytes(data, 0);

    tagTable.toBytes(data, 128);
    var offset = 128 + 4 + tagTable.length * 12;
    for (final tag in tagTable.tags) {
      stream.seek(tag.offset.value);
      final list = stream.readBytes(tag.elementSize.value);
      data.buffer.asUint8List(offset, tag.elementSize.value).setAll(0, list);
      offset += tag.elementSize.value;
    }
    data.setUint32(0, offset); // Update total size

    return Uint8List.view(data.buffer);
  }
}
