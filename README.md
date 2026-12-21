[![Version](https://img.shields.io/pub/v/icc_parser.svg)](https://pub.dev/packages/icc_parser) [![codecov](https://codecov.io/gh/NicolaVerbeeck/dart_icc_parser/graph/badge.svg?token=PRSHAXR5EM)](https://codecov.io/gh/NicolaVerbeeck/dart_icc_parser)

Pure dart implementation of (a subset of) ICC 4.4 color profiles and transformations.

## Features

- Parse ICC profiles (version 4.4 and lower)
- Create color transformations from ICC profiles (not all tags are supported yet) 

## Getting started

For publicly available color profiles, see [ICC's website](https://www.color.org/profiles2.xalter).

## Usage

```dart
ColorProfile load(String path) {
  final bytes = File(path).readAsBytesSync();
  return ColorProfile.fromBytes(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
  );
}

final cmm = ColorProfileCmm();
// CMYK to RGB: the first profile is used from its colour space to the
// profile connection space (PCS), the second one from the PCS.
final steps = cmm.buildTransformationsFromProfiles(
  [load('cmyk.icc'), load('rgb.icc')],
  intent: ColorProfileRenderingIntent.icRelativeColorimetric,
);

final rgb = cmm.apply(steps, Float64List.fromList([0.1, 0.2, 0.3, 0.4]));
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

Malformed profiles throw an `IccFormatException`; valid profiles that use
something this library does not support throw an
`UnsupportedProfileException`.

## Additional information

This package is still under development and not all tags are supported yet. 
If you need a specific tag, please open an issue or a pull request.