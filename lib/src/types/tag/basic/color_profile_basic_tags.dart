// The basic tag types of ICC.1:2022 chapter 10 that hold metadata, and the
// v2 textDescriptionType.

import 'dart:convert';
import 'dart:typed_data';

import 'package:icc_parser/src/error.dart';
import 'package:icc_parser/src/types/color_profile_primitives.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag.dart';
import 'package:icc_parser/src/types/tag/color_profile_tag_type.dart';
import 'package:icc_parser/src/utils/data_stream.dart';
import 'package:meta/meta.dart';

void _checkSignature(DataStream data, ColorProfileTagType type) {
  final signature = data.readUnsigned32Number().value;
  if (signature != type.code) {
    throw InvalidSignatureException(expected: type.code, got: signature);
  }
  data.skip(4); // reserved
}

double _u16Fixed16(DataStream data) =>
    data.readUnsigned32Number().value / 65536;

String _ascii(Uint8List bytes) {
  final end = bytes.indexOf(0);
  return latin1.decode(Uint8List.sublistView(bytes, 0, end < 0 ? null : end));
}

/// An s15Fixed16ArrayType ('sf32') tag, such as the chromatic adaptation
/// matrix ('chad').
@immutable
final class ColorProfileS15Fixed16ArrayTag implements ColorProfileTag {
  /// The numbers.
  final Float64List values;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigS15Fixed16ArrayType;

  /// Creates the tag.
  const ColorProfileS15Fixed16ArrayTag(this.values);

  /// Parses the tag of [size] bytes.
  factory ColorProfileS15Fixed16ArrayTag.fromBytes(
    DataStream data, {
    required int size,
  }) {
    _checkSignature(data, ColorProfileTagType.icSigS15Fixed16ArrayType);
    final count = (size - 8) ~/ 4;
    data.ensureAvailable(count * 4);
    return ColorProfileS15Fixed16ArrayTag(
      Float64List.fromList([
        for (var i = 0; i < count; ++i) data.readSigned15Fixed16Number().value,
      ]),
    );
  }
}

/// A textType ('text') tag: 7-bit ASCII text.
@immutable
final class ColorProfileTextTag implements ColorProfileTag {
  /// The text.
  final String text;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigTextType;

  /// Creates the tag.
  const ColorProfileTextTag(this.text);

  /// Parses the tag of [size] bytes.
  factory ColorProfileTextTag.fromBytes(DataStream data, {required int size}) {
    _checkSignature(data, ColorProfileTagType.icSigTextType);
    return ColorProfileTextTag(_ascii(data.readBytes(size - 8)));
  }
}

/// A v2 textDescriptionType ('desc') tag. Only the ASCII description is
/// kept; the Unicode and ScriptCode versions, when present, are read too.
@immutable
final class ColorProfileTextDescriptionTag implements ColorProfileTag {
  /// The ASCII description.
  final String text;

  /// The Unicode description, if the tag has one.
  final String? unicodeText;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigTextDescriptionType;

  /// Creates the tag.
  const ColorProfileTextDescriptionTag(this.text, {this.unicodeText});

  /// Parses the tag of [size] bytes. Many v2 profiles end the tag early, so
  /// the Unicode part is read only if it is there.
  factory ColorProfileTextDescriptionTag.fromBytes(
    DataStream data, {
    required int size,
  }) {
    final end = data.position + size;
    _checkSignature(data, ColorProfileTagType.icSigTextDescriptionType);
    final count = data.readUnsigned32Number().value;
    final text = _ascii(data.readBytes(count));
    String? unicode;
    if (end - data.position >= 8) {
      data.skip(4); // language code
      final characters = data.readUnsigned32Number().value;
      if (characters > 0 && end - data.position >= characters * 2) {
        final bytes = data.readBytes(characters * 2);
        unicode = String.fromCharCodes([
          for (var i = 0; i + 1 < bytes.length; i += 2)
            bytes[i] << 8 | bytes[i + 1],
        ]).split('\u0000').first;
      }
    }
    return ColorProfileTextDescriptionTag(text, unicodeText: unicode);
  }
}

/// The bytes the texts of an mluc tag smaller than this may add up to; see
/// [ColorProfileMultiLocalizedUnicodeTag.fromBytes].
const _maxMlucOverlap = 1 << 20;

/// One text of a [ColorProfileMultiLocalizedUnicodeTag].
@immutable
final class ColorProfileLocalizedText {
  /// ISO 639-1 language code, such as `en`.
  final String language;

  /// ISO 3166-1 country code, such as `US`.
  final String country;

  /// The text.
  final String text;

  /// Creates a text.
  const ColorProfileLocalizedText(this.language, this.country, this.text);
}

/// A multiLocalizedUnicodeType ('mluc') tag: one text per language.
@immutable
final class ColorProfileMultiLocalizedUnicodeTag implements ColorProfileTag {
  /// The texts.
  final List<ColorProfileLocalizedText> texts;

  @override
  ColorProfileTagType get type =>
      ColorProfileTagType.icSigMultiLocalizedUnicodeType;

  /// Creates the tag.
  const ColorProfileMultiLocalizedUnicodeTag(this.texts);

  /// The text for [language] (and [country] if given), the English one if
  /// there is none, or the first one.
  String? textFor({String language = 'en', String? country}) {
    if (texts.isEmpty) return null;
    for (final t in texts) {
      if (t.language == language && (country == null || t.country == country)) {
        return t.text;
      }
    }
    for (final t in texts) {
      if (t.language == 'en') return t.text;
    }
    return texts.first.text;
  }

  /// Parses the tag of [size] bytes.
  factory ColorProfileMultiLocalizedUnicodeTag.fromBytes(
    DataStream data, {
    required int size,
  }) {
    final start = data.position;
    _checkSignature(data, ColorProfileTagType.icSigMultiLocalizedUnicodeType);
    final count = data.readUnsigned32Number().value;
    final recordSize = data.readUnsigned32Number().value;
    if (recordSize < 12) {
      throw IccFormatException(
        'mluc records have at least 12 bytes, not $recordSize',
        offset: start,
      );
    }
    data.ensureAvailable(count * recordSize);
    final records = [
      for (var i = 0; i < count; ++i)
        () {
          data.seek(start + 16 + i * recordSize);
          final language = data.readBytes(2);
          final country = data.readBytes(2);
          final length = data.readUnsigned32Number().value;
          final offset = data.readUnsigned32Number().value;
          return (
            latin1.decode(language),
            latin1.decode(country),
            length,
            offset,
          );
        }(),
    ];
    final texts = <ColorProfileLocalizedText>[];
    // Records may share a text, which is decoded once. Texts may also
    // overlap, such as one that ends another, as iccDEV allows; but records
    // that each take most of a large tag would decode many times its bytes.
    // So together the distinct texts may be as long as the tag, or 1 MiB for
    // a smaller tag.
    final decoded = <(int, int), String>{};
    final limit = size > _maxMlucOverlap ? size : _maxMlucOverlap;
    var budget = limit;
    for (final (language, country, length, offset) in records) {
      if (offset + length > size) {
        throw IccFormatException(
          'mluc text of $length bytes at $offset lies outside the '
          '$size bytes of the tag',
          offset: start,
        );
      }
      var text = decoded[(offset, length)];
      if (text == null) {
        budget -= length;
        if (budget < 0) {
          throw IccFormatException(
            'The mluc texts overlap: together they are longer than '
            '$limit bytes',
            offset: start,
          );
        }
        data.seek(start + offset);
        final bytes = data.readBytes(length);
        text = decoded[(offset, length)] = String.fromCharCodes([
          for (var i = 0; i + 1 < bytes.length; i += 2)
            bytes[i] << 8 | bytes[i + 1],
        ]);
      }
      texts.add(ColorProfileLocalizedText(language, country, text));
    }
    return ColorProfileMultiLocalizedUnicodeTag(texts);
  }
}

/// A signatureType ('sig ') tag, such as the technology tag.
@immutable
final class ColorProfileSignatureTag implements ColorProfileTag {
  /// The signature.
  final int signature;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigSignatureType;

  /// Creates the tag.
  const ColorProfileSignatureTag(this.signature);

  /// Parses the tag.
  factory ColorProfileSignatureTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigSignatureType);
    return ColorProfileSignatureTag(data.readUnsigned32Number().value);
  }
}

/// A dateTimeType ('dtim') tag.
@immutable
final class ColorProfileDateTimeTag implements ColorProfileTag {
  /// The date and time.
  final DateTimeNumber dateTime;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigDateTimeType;

  /// Creates the tag.
  const ColorProfileDateTimeTag(this.dateTime);

  /// Parses the tag.
  factory ColorProfileDateTimeTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigDateTimeType);
    return ColorProfileDateTimeTag(data.readDateTime());
  }
}

/// A measurementType ('meas') tag: the conditions of the measurements.
@immutable
final class ColorProfileMeasurementTag implements ColorProfileTag {
  /// Standard observer: 0 unknown, 1 CIE 1931, 2 CIE 1964.
  final int observer;

  /// XYZ of the measurement backing.
  final XYZNumber backing;

  /// Measurement geometry: 0 unknown, 1 0/45 or 45/0, 2 0/d or d/0.
  final int geometry;

  /// Measurement flare, from 0 to 1.
  final double flare;

  /// Standard illuminant: 1 D50, 2 D65, 3 D93, 4 F2, 5 D55, 6 A, 7 E, 8 F8.
  final int illuminant;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigMeasurementType;

  /// Creates the tag.
  const ColorProfileMeasurementTag({
    required this.observer,
    required this.backing,
    required this.geometry,
    required this.flare,
    required this.illuminant,
  });

  /// Parses the tag.
  factory ColorProfileMeasurementTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigMeasurementType);
    return ColorProfileMeasurementTag(
      observer: data.readUnsigned32Number().value,
      backing: data.readXYZNumber(),
      geometry: data.readUnsigned32Number().value,
      flare: _u16Fixed16(data),
      illuminant: data.readUnsigned32Number().value,
    );
  }
}

/// A viewingConditionsType ('view') tag.
@immutable
final class ColorProfileViewingConditionsTag implements ColorProfileTag {
  /// Absolute XYZ of the illuminant, in cd/m².
  final XYZNumber illuminant;

  /// Absolute XYZ of the surround, in cd/m².
  final XYZNumber surround;

  /// Standard illuminant, as in [ColorProfileMeasurementTag.illuminant].
  final int illuminantType;

  @override
  ColorProfileTagType get type =>
      ColorProfileTagType.icSigViewingConditionsType;

  /// Creates the tag.
  const ColorProfileViewingConditionsTag({
    required this.illuminant,
    required this.surround,
    required this.illuminantType,
  });

  /// Parses the tag.
  factory ColorProfileViewingConditionsTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigViewingConditionsType);
    return ColorProfileViewingConditionsTag(
      illuminant: data.readXYZNumber(),
      surround: data.readXYZNumber(),
      illuminantType: data.readUnsigned32Number().value,
    );
  }
}

/// A chromaticityType ('chrm') tag: the chromaticity of each colorant.
@immutable
final class ColorProfileChromaticityTag implements ColorProfileTag {
  /// Phosphor or colorant type: 0 unknown, 1 ITU-R BT.709, 2 SMPTE RP145,
  /// 3 EBU Tech. 3213-E, 4 P22.
  final int colorantType;

  /// CIE xy of each channel.
  final List<(double x, double y)> chromaticities;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigChromaticityType;

  /// Creates the tag.
  const ColorProfileChromaticityTag(this.colorantType, this.chromaticities);

  /// Parses the tag.
  factory ColorProfileChromaticityTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigChromaticityType);
    final channels = data.readUnsigned16Number().value;
    final colorantType = data.readUnsigned16Number().value;
    data.ensureAvailable(channels * 8);
    return ColorProfileChromaticityTag(colorantType, [
      for (var i = 0; i < channels; ++i) (_u16Fixed16(data), _u16Fixed16(data)),
    ]);
  }
}

/// One colorant of a [ColorProfileColorantTableTag].
@immutable
final class ColorProfileColorant {
  /// The colorant's name.
  final String name;

  /// Its PCS value as stored, 3 values from 0 to 65535 (Lab in the 16 bit
  /// v2 encoding, or XYZ as u1Fixed15).
  final Uint16List pcs;

  /// Creates a colorant.
  const ColorProfileColorant(this.name, this.pcs);
}

/// A colorantTableType ('clrt') tag: the names and PCS values of the
/// colorants of the device.
@immutable
final class ColorProfileColorantTableTag implements ColorProfileTag {
  /// The colorants, in the order of the device channels.
  final List<ColorProfileColorant> colorants;

  @override
  ColorProfileTagType get type => ColorProfileTagType.icSigColorantTableType;

  /// Creates the tag.
  const ColorProfileColorantTableTag(this.colorants);

  /// Parses the tag.
  factory ColorProfileColorantTableTag.fromBytes(DataStream data) {
    _checkSignature(data, ColorProfileTagType.icSigColorantTableType);
    final count = data.readUnsigned32Number().value;
    data.ensureAvailable(count * 38);
    return ColorProfileColorantTableTag([
      for (var i = 0; i < count; ++i)
        ColorProfileColorant(
          _ascii(data.readBytes(32)),
          Uint16List.fromList([
            for (var c = 0; c < 3; ++c) data.readUnsigned16Number().value,
          ]),
        ),
    ]);
  }
}
