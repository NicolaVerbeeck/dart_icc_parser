import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_enums.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/color_profile_tag_table.dart';
import 'package:icc_parser/src/types/tag/basic/color_profile_basic_tags.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:icc_parser/src/utils/md5.dart';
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

  /// Parses a profile from its [bytes].
  ///
  /// Throws an [IccFormatException] when the data is not an ICC profile.
  factory ColorProfile.parse(Uint8List bytes) => ColorProfile.fromBytes(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
  );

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
  ///
  /// A tag is parsed once: every call, and every transform built from this
  /// profile, gets the same object. Do not change the lists it holds; they
  /// would no longer match the profile's data, which [write] copies. (Tags
  /// whose data overlaps that of other tags, without being the same, are
  /// kept only while the tags kept cover no more bytes than the profile has;
  /// past that they are parsed on every call.)
  ColorProfileTag? findTag(ICCColorProfileTag tag) =>
      findTagBySignature(tag.code);

  /// Gets and parses the tag with the given [signature], such as
  /// `0x64657363` for 'desc'; for tags [ICCColorProfileTag] does not list.
  /// See [findTag].
  ColorProfileTag? findTagBySignature(int signature) {
    final entry = tagTable.tags.firstWhereOrNull(
      (element) => element.signature.value == signature,
    );
    if (entry == null) return null;
    // Tags are parsed once; tags that share their data share the result.
    final cache = _tagCache[this] ??= _TagCache();
    final key = (entry.offset.value, entry.elementSize.value);
    final cached = cache.tags[key];
    if (cached != null) return cached;
    final tag = entry.read(stream);
    // Tags whose data overlaps without being the same are parsed once each:
    // many of them over one large tag would keep many times the profile's
    // size. So the tags kept may cover as many bytes as the profile has;
    // past that, a tag is parsed again on every call.
    final size = entry.elementSize.value;
    if (cache.bytes + size <= stream.length) {
      cache
        ..bytes += size
        ..tags[key] = tag;
    }
    return tag;
  }

  static final _tagCache = Expando<_TagCache>();

  /// The signatures of the profile's tags, in the order of its tag table.
  List<int> get tagSignatures => [
    for (final entry in tagTable.tags) entry.signature.value,
  ];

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
  ///
  /// Tag data is 4-byte aligned, and tags that share their data in this
  /// profile share it in the written one. The header is written from
  /// [header], with the reserved bytes of the profile this one was read
  /// from, except for the size and, for version 4 profiles and later, the
  /// profile ID, which is computed again; version 2 profiles get a zero ID.
  Uint8List write() {
    final tags = tagTable.tags;
    final tableEnd = 128 + 4 + tags.length * 12;
    final placed = <(int, int), int>{};
    final entries = <(int, int, int)>[];
    final tagData = BytesBuilder(copy: false);
    var next = tableEnd;
    for (final tag in tags) {
      final key = (tag.offset.value, tag.elementSize.value);
      var offset = placed[key];
      if (offset == null) {
        offset = next;
        placed[key] = offset;
        stream.seek(tag.offset.value);
        tagData.add(stream.readBytes(tag.elementSize.value));
        next += tag.elementSize.value;
        final padding = (4 - next % 4) % 4;
        tagData.add(Uint8List(padding));
        next += padding;
      }
      entries.add((tag.signature.value, offset, tag.elementSize.value));
    }

    final bytes = Uint8List(next);
    // The reserved bytes of the header come from the stream, its fields
    // from [header], which may not be the header the stream holds.
    stream.seek(0);
    bytes.setRange(0, 128, stream.readBytes(128));
    final data = ByteData.sublistView(bytes);
    header.toBytes(data, 0);
    data
      ..setUint32(0, next)
      ..setUint32(128, entries.length);
    for (var i = 0; i < entries.length; ++i) {
      final (signature, offset, size) = entries[i];
      data
        ..setUint32(132 + i * 12, signature)
        ..setUint32(136 + i * 12, offset)
        ..setUint32(140 + i * 12, size);
    }
    bytes.setRange(tableEnd, next, tagData.takeBytes());

    bytes.fillRange(84, 100, 0);
    if (!isVersion2) {
      bytes.setRange(84, 100, computeProfileId(bytes));
    }
    return bytes;
  }

  /// The profile ID of the profile in [bytes], as ICC.1:2022 7.2.18
  /// defines it: the MD5 digest of the profile with its flags, rendering
  /// intent and profile ID fields set to zero.
  ///
  /// Throws an [IccFormatException] if [bytes] is shorter than a header.
  static Uint8List computeProfileId(Uint8List bytes) {
    if (bytes.length < 128) {
      throw IccFormatException(
        'A profile has at least a header of 128 bytes, not ${bytes.length}',
      );
    }
    final copy = Uint8List.fromList(bytes)
      ..fillRange(44, 48, 0)
      ..fillRange(64, 68, 0)
      ..fillRange(84, 100, 0);
    return md5(copy);
  }

  /// Whether the profile ID in the header matches the profile's data. A
  /// profile without an ID (all zero) has none to check: null. An ID is
  /// not valid when the size in the header is less than a header.
  ///
  /// The data is that of [stream], with the header fields of [header],
  /// which may not be the header the stream holds.
  bool? get hasValidProfileId {
    if (header.profileID.every((b) => b == 0)) return null;
    final size = header.size.value;
    if (size < 128 || stream.length < 128) return false;
    stream.seek(0);
    final bytes = Uint8List.fromList(
      stream.readBytes(size <= stream.length ? size : stream.length),
    );
    header.toBytes(ByteData.sublistView(bytes), 0);
    final id = computeProfileId(bytes);
    for (var i = 0; i < 16; ++i) {
      if (id[i] != header.profileID[i]) return false;
    }
    return true;
  }
}

/// The parsed tags of a [ColorProfile], by offset and size, and the bytes
/// they cover.
class _TagCache {
  final tags = <(int, int), ColorProfileTag>{};
  int bytes = 0;
}
