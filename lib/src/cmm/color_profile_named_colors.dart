import 'dart:math' as math;
import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_pcs.dart';
import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/types/tag/color_profile_tags.dart';
import 'package:icc_parser/src/types/tag/named/color_profile_tag_named_color2.dart';
import 'package:meta/meta.dart';

/// A named colour of a named colour profile.
@immutable
final class ColorProfileNamedColor {
  /// The full name: the profile's prefix, the colour's name and the suffix.
  final String name;

  /// The value in the PCS of the named colour profile, in the encoding of
  /// the API: v4 Lab (L/100, (a+128)/255, (b+128)/255) or plain XYZ. See
  /// [pcsIn] for the value in a given PCS.
  final Float64List pcs;

  /// The colour in CIELAB (L* 0 to 100, a* and b*).
  final Float64List lab;

  /// The device values, from 0 to 1, in the profile's colour space. Empty
  /// when the profile gives none.
  final Float64List device;

  /// Creates a named colour.
  const ColorProfileNamedColor({
    required this.name,
    required this.pcs,
    required this.lab,
    required this.device,
  });

  /// The colour as a PCS value of [space], Lab or XYZ, in the encoding of
  /// the API: v4 Lab (L/100, (a+128)/255, (b+128)/255) or plain XYZ.
  ///
  /// This is the value to give to a chain whose first profile has that PCS
  /// ([ColorProfileHeader.resolvedPcs]), whatever the PCS of the named
  /// colour profile. Throws a [BadSpaceLinkException] for any other colour
  /// space.
  Float64List pcsIn(ColorSpaceSignature space) => switch (space) {
    ColorSpaceSignature.icSigLabData => Float64List.fromList([
      lab[0] / 100,
      (lab[1] + 128) / 255,
      (lab[2] + 128) / 255,
    ]),
    ColorSpaceSignature.icSigXYZData => _labToXyz(lab),
    _ => throw const BadSpaceLinkException(),
  };

  static Float64List _labToXyz(Float64List lab) {
    final xyz = Float64List(3);
    ColorProfilePCSUtils.icLabToXYZ(xyz, lab: lab);
    return xyz;
  }
}

/// The colours of a named colour profile (its namedColor2Type tag), with the
/// lookups of iccDEV's CIccTagNamedColor2: by name, and the nearest colour
/// to a PCS value.
///
/// To convert a named colour, give its PCS value to the other profiles, used
/// from the PCS: a chain from
/// `ColorProfileCmm.buildTransformationsFromProfiles(profiles,
/// sourceIsPcs: true)` takes [ColorProfileNamedColor.pcsIn] of the PCS of the
/// first of them. [ColorProfileNamedColor.pcs] is the value in the PCS of
/// the named colour profile, which need not be the same: most named colour
/// profiles use Lab and most display profiles XYZ.
@immutable
final class ColorProfileNamedColors {
  /// The PCS of the profile, Lab or XYZ.
  final ColorSpaceSignature pcs;

  /// The colour space of the device values.
  final ColorSpaceSignature deviceSpace;

  /// The colours, in the order of the profile.
  final List<ColorProfileNamedColor> colors;

  final Map<String, ColorProfileNamedColor> _byName;

  const ColorProfileNamedColors._(
    this.pcs,
    this.deviceSpace,
    this.colors,
    this._byName,
  );

  /// Reads the named colours of [profile].
  ///
  /// Throws a [MissingTagException] if it has no namedColor2Type tag and a
  /// [BadSpaceLinkException] if its PCS is not Lab or XYZ.
  factory ColorProfileNamedColors.fromProfile(ColorProfile profile) {
    final tag = profile.findTag(ICCColorProfileTag.icSigNamedColor2Tag);
    if (tag is! ColorProfileTagNamedColor2) {
      throw MissingTagException(ICCColorProfileTag.icSigNamedColor2Tag);
    }
    final pcs = resolveColorSpaceSignature(profile.header.pcs);
    if (pcs != ColorSpaceSignature.icSigLabData &&
        pcs != ColorSpaceSignature.icSigXYZData) {
      throw const BadSpaceLinkException();
    }
    final colors = [
      for (final entry in tag.entries)
        _color(tag.prefix + entry.rootName + tag.suffix, entry, pcs),
    ];
    final byName = <String, ColorProfileNamedColor>{};
    for (final color in colors) {
      byName.putIfAbsent(color.name, () => color);
    }
    return ColorProfileNamedColors._(
      pcs,
      profile.header.resolvedColorSpace,
      List.unmodifiable(colors),
      byName,
    );
  }

  static ColorProfileNamedColor _color(
    String name,
    ColorProfileNamedColor2Entry entry,
    ColorSpaceSignature pcs,
  ) {
    final Float64List value;
    if (pcs == ColorSpaceSignature.icSigLabData) {
      // namedColor2Type stores Lab in the 16 bit v2 encoding, where 0xFF00
      // is L* 100 and a* 127.
      value = Float64List.fromList([for (final v in entry.pcs) v / 65280]);
    } else {
      value = Float64List.fromList([for (final v in entry.pcs) v / 32768]);
    }
    return ColorProfileNamedColor(
      name: name,
      pcs: value,
      lab: _toLab(value, pcs),
      device: Float64List.fromList([for (final v in entry.device) v / 65535]),
    );
  }

  static Float64List _toLab(List<double> value, ColorSpaceSignature pcs) {
    final lab = Float64List(3);
    if (pcs == ColorSpaceSignature.icSigLabData) {
      lab
        ..[0] = value[0] * 100
        ..[1] = value[1] * 255 - 128
        ..[2] = value[2] * 255 - 128;
    } else {
      ColorProfilePCSUtils.icXYZtoLab(lab, xyz: Float64List.fromList(value));
    }
    return lab;
  }

  /// The colour with the full [name], or null.
  ColorProfileNamedColor? operator [](String name) => _byName[name];

  /// The colour nearest to [pcsValue], a PCS value in the encoding of the
  /// API, by CIE76 colour difference; the first of equally near colours.
  ///
  /// [space] is the colour space of [pcsValue], Lab or XYZ: the PCS of the
  /// profile the value comes from. By default it is the PCS of this
  /// profile. Throws a [BadSpaceLinkException] for any other colour space
  /// and a [StateError] if the profile has no colours.
  ColorProfileNamedColor nearest(
    List<double> pcsValue, {
    ColorSpaceSignature? space,
  }) {
    final valueSpace = space ?? pcs;
    if (valueSpace != ColorSpaceSignature.icSigLabData &&
        valueSpace != ColorSpaceSignature.icSigXYZData) {
      throw const BadSpaceLinkException();
    }
    if (colors.isEmpty) throw StateError('The profile has no named colours');
    final lab = _toLab(pcsValue, valueSpace);
    var best = colors.first;
    var bestDistance = double.infinity;
    for (final color in colors) {
      final distance = math.sqrt(
        math.pow(lab[0] - color.lab[0], 2) +
            math.pow(lab[1] - color.lab[1], 2) +
            math.pow(lab[2] - color.lab[2], 2),
      );
      if (distance < bestDistance) {
        best = color;
        bestDistance = distance;
      }
    }
    return best;
  }
}
