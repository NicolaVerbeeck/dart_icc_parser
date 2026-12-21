[![Version](https://img.shields.io/pub/v/icc_parser.svg)](https://pub.dev/packages/icc_parser) [![codecov](https://codecov.io/gh/NicolaVerbeeck/dart_icc_parser/graph/badge.svg?token=PRSHAXR5EM)](https://codecov.io/gh/NicolaVerbeeck/dart_icc_parser)

A pure Dart library that reads ICC colour profiles (versions 2 and 4, up to
ICC.1:2022) and converts colours with them. The colour management code is a
port of [iccDEV](https://github.com/InternationalColorConsortium/iccDEV), the
ICC's reference implementation, and its results are tested against iccDEV's.

## Features

- Read profiles: the header, the tag table and the tags, including LUTs,
  curves, named colours and metadata such as the description and copyright.
  Write them back, with the profile ID computed again.
- Convert colours through chains of profiles: input, display, output, colour
  space, abstract and device link profiles, with gray, RGB, CMYK and up to 15
  colorants.
- All four rendering intents, black point compensation, gamut checks and
  soft proofing (preview).
- Named colour profiles: look colours up by name, or find the nearest name to
  a colour.
- Malformed profiles fail with an exception rather than a crash or a huge
  allocation.

Not supported: iccMAX (version 5) features, such as `mpet` tags, spectral
data and multiplex connection spaces.

## Libraries

The package has two libraries; import the one you need.

| Import | For |
| --- | --- |
| `package:icc_parser/icc_parser.dart` | Reading and writing profiles |
| `package:icc_parser/icc_cmm.dart` | Converting colours; it also exports `icc_parser.dart` |

## Reading a profile

```dart
import 'dart:io';

import 'package:icc_parser/icc_parser.dart';

void main() {
  final profile = ColorProfile.parse(File('profile.icc').readAsBytesSync());
  print(profile.description);
  print(profile.header.resolvedColorSpace);

  final white = profile.findTag(ICCColorProfileTag.icSigMediaWhitePointTag);
  if (white is ColorProfileXYZTag) print(white.xyz.first);
}
```

`findTag` returns tags of types this library does not parse as a
`ColorProfileUnknownTag` holding their bytes; `write()` gives the bytes of the
profile.

## Converting colours

```dart
import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_cmm.dart';

void main() {
  ColorProfile load(String path) =>
      ColorProfile.parse(File(path).readAsBytesSync());

  final cmm = ColorProfileCmm();
  // CMYK to RGB: the first profile is used from its colour space to the
  // profile connection space (PCS), the second one from the PCS.
  final steps = cmm.buildTransformationsFromProfiles(
    [load('cmyk.icc'), load('rgb.icc')],
    intent: ColorProfileRenderingIntent.icRelativeColorimetric,
  );

  final rgb = cmm.apply(steps, Float64List.fromList([0.1, 0.2, 0.3, 0.4]));
  print(rgb);
}
```

`buildTransformationsFromProfiles` works out the direction of each profile
the way the ICC's reference implementation does: the first profile converts
to the PCS (or from it, with `sourceIsPcs: true`), each next one goes the
other way, abstract profiles always convert PCS to PCS, and a device link can
only come first or after a profile used from the PCS; the profile after a
link takes the device values the link gives, or, when the link gives Lab or
XYZ, PCS values, which an abstract profile can take. To choose the directions
yourself, create a `ColorProfileTransform` per profile and pass them to
`buildTransformations`.

Values are `Float64List`s:

- device values (RGB, CMYK, gray, ...) from 0 to 1;
- Lab in the ICC v4 encoding: L / 100, (a + 128) / 255 and (b + 128) / 255;
- XYZ as plain values, relative to the D50 white (0.9642, 1, 0.8249).

These encodings apply to PCS values, which include the values an abstract
profile takes and the Lab or XYZ values a device link gives. Lab or XYZ
values that enter or leave a chain on a profile's device side, such as the
data of a Lab or XYZ colour space profile, are device values in the profile's
own encoding, as in the ICC's reference implementation. Like it, an abstract
profile with a `lut16` tag reads its Lab input in the v2 encoding of that tag.

Named colour profiles are read with `ColorProfileNamedColors.fromProfile`,
which looks colours up by name and finds the nearest name to a PCS value. To
convert a named colour, give `pcsIn(profile.header.resolvedPcs)` to a chain
that starts from the PCS of `profile`.
Gamut checks and soft proofing use `ColorProfileTransformLutType.gamut` and
`ColorProfileTransformLutType.preview` with `ColorProfileTransform.create`.

## Errors

Malformed profiles throw an `IccFormatException` (from `icc_parser.dart`).
From `icc_cmm.dart`, profiles that do not connect in a chain throw a
`BadSpaceLinkException`, a profile without a tag its transform needs throws a
`MissingTagException`, and valid profiles that use something this library
does not support throw an `UnsupportedProfileException`.

## Additional information

For publicly available colour profiles, see the
[ICC's website](https://www.color.org/profiles2.xalter).

Issues and pull requests are welcome on
[GitHub](https://github.com/NicolaVerbeeck/dart_icc_parser). The package is
licensed under the Apache License 2.0; the parts ported from iccDEV are also
under its BSD 3-Clause licence, see `THIRD_PARTY_NOTICES.md`.
