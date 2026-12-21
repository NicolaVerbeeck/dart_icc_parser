import 'dart:convert';
import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:meta/meta.dart';

/// One colour of a namedColor2Type tag.
@immutable
final class ColorProfileNamedColor2Entry {
  /// The root name; the full name adds the tag's prefix and suffix.
  final String rootName;

  /// The 3 PCS values as stored, from 0 to 65535.
  final Uint16List pcs;

  /// The device values as stored, from 0 to 65535; may be empty.
  final Uint16List device;

  /// Creates an entry.
  const ColorProfileNamedColor2Entry(this.rootName, this.pcs, this.device);
}

/// A namedColor2Type ('ncl2') tag: named colours with their PCS and device
/// values (ICC.1:2022 10.17).
@immutable
final class ColorProfileTagNamedColor2 implements ColorProfileTag {
  /// Vendor specific flags.
  final int vendorFlags;

  /// Prefix of every colour name.
  final String prefix;

  /// Suffix of every colour name.
  final String suffix;

  /// Number of device values per colour.
  final int deviceCoordinateCount;

  /// The colours.
  final List<ColorProfileNamedColor2Entry> entries;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigNamedColor2Type;

  /// Creates the tag.
  const ColorProfileTagNamedColor2({
    required this.vendorFlags,
    required this.prefix,
    required this.suffix,
    required this.deviceCoordinateCount,
    required this.entries,
  });

  /// Parses the tag.
  factory ColorProfileTagNamedColor2.fromBytes(DataStream data) {
    final signature = data.readUnsigned32Number().value;
    if (signature != ColorProfileTagType.icSigNamedColor2Type.code) {
      throw InvalidSignatureException(
        expected: ColorProfileTagType.icSigNamedColor2Type.code,
        got: signature,
      );
    }
    data.skip(4);
    final vendorFlags = data.readUnsigned32Number().value;
    final count = data.readUnsigned32Number().value;
    final deviceCount = data.readUnsigned32Number().value;
    if (deviceCount > 15) {
      throw IccFormatException(
        'A named colour has 0 to 15 device values, not $deviceCount',
        offset: data.position,
      );
    }
    final prefix = _name(data);
    final suffix = _name(data);
    data.ensureAvailable(count * (32 + 6 + deviceCount * 2));
    final entries = List.generate(count, (_) {
      final root = _name(data);
      final pcs = Uint16List.fromList([
        for (var i = 0; i < 3; ++i) data.readUnsigned16Number().value,
      ]);
      final device = Uint16List.fromList([
        for (var i = 0; i < deviceCount; ++i) data.readUnsigned16Number().value,
      ]);
      return ColorProfileNamedColor2Entry(root, pcs, device);
    });
    return ColorProfileTagNamedColor2(
      vendorFlags: vendorFlags,
      prefix: prefix,
      suffix: suffix,
      deviceCoordinateCount: deviceCount,
      entries: entries,
    );
  }

  /// A 32 byte name, up to its first 0.
  static String _name(DataStream data) {
    final bytes = data.readBytes(32);
    final end = bytes.indexOf(0);
    return latin1.decode(Uint8List.sublistView(bytes, 0, end < 0 ? 32 : end));
  }
}
