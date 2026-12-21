## 1.0.1

- An abstract profile whose data colour space or PCS is not Lab or XYZ, such as a CMYK profile marked abstract, throws a `BadSpaceLinkException` when its transform is created. It used to be accepted as taking PCS values, and `ColorProfileCmm.apply` then threw an `ArgumentError` (#43)

## 1.0.0

- **Breaking**: the package has two libraries. `package:icc_parser/icc_parser.dart` reads and writes profiles; `package:icc_parser/icc_cmm.dart` converts colours (`ColorProfileCmm`, `ColorProfileTransform`, `ColorProfileNamedColors`, the transform enums, and `BadSpaceLinkException`, `MissingTagException`, `UnsupportedProfileException` and `MatrixCannotBeInvertedException`) and also exports `icc_parser.dart`. Code that converts colours imports `icc_cmm.dart` instead of `icc_parser.dart`; code that only reads profiles keeps its import
- Add `THIRD_PARTY_NOTICES.md` with the licence of iccDEV, which parts of this library are ported from
- Do not clamp negative XYZ in the PCS adjustment of perceptual intent, absolute colorimetric intent and black point compensation, as iccDEV: matrix/TRC display profiles used from the PCS in perceptual intent or with BPC were off for dark and saturated colours
- Lab and XYZ values on a device side of a chain keep the profile's own encoding, as in iccDEV: the data of XYZ colour space profiles and the Lab input of v2 lut16 abstract profiles were converted as if they were v4 PCS values
- A named colour profile used as a transform throws an `UnsupportedProfileException` that points to `ColorProfileNamedColors`
- Fix `ColorProfile.write()`: tags are 4-byte aligned (written profiles could not be read back), shared tag data is written once, the header keeps its reserved bytes, and version 4 profiles get their profile ID computed again. Add `ColorProfile.computeProfileId` and `hasValidProfileId`
- Export the tag model (`ICCColorProfileTag`, `ColorProfileTag` and the tag classes, the tag table and entries), so `findTag` can be used without importing `src/`. Add `ColorProfile.parse(Uint8List)`, `findTagBySignature` and `tagSignatures`; parsed tags are cached, as long as the tags kept cover no more bytes than the profile has
- Parse the metadata tag types: `desc` (v2 text description), `mluc`, `text`, `sf32` (such as the chromatic adaptation matrix), `sig `, `dtim`, `meas`, `view`, `chrm` and `clrt`. `ColorProfile` gets `description` and `copyright`
- Add gamut (`gamt` tag) and preview (`pre0`-`pre2` tags, for soft proofing) transforms: `ColorProfileTransformLutType.gamut` and `.preview`, as in iccDEV, in every intent. In absolute colorimetric intent a preview scales the PCS to relative colorimetric before its table and back to absolute after it
- Add named colour profiles: the `ncl2` tag and `ColorProfileNamedColors`, which looks colours up by name and finds the nearest colour to a PCS value (CIE76), as iccDEV's CIccTagNamedColor2. A named colour gives its value in the PCS of the profile it is converted with (`pcsIn`, with `ColorProfileHeader.resolvedPcs`)
- Add the saturation and absolute colorimetric rendering intents. Absolute colorimetric uses the relative colorimetric tags and scales the PCS from D50 to the media white point, as in iccDEV; a profile without a media white point tag uses its header illuminant, which makes it the same as relative colorimetric. `ColorProfileRenderingIntent` gets a `code` with the ICC intent number
- **Breaking**: the PCS illuminant of profiles below version 5 is D50 whatever their header says, and exactly iccDEV's 0.9642, 1, 0.8249 rather than the s15Fixed16 numbers a header stores for D50: a header illuminant that is not D50 no longer changes the conversions between Lab and XYZ, and the results of those conversions move by about 1e-5 at most from 0.2.0, closer to iccDEV. `ColorProfile.getNormIlluminantXYZ` returns a `List<double>` instead of a `List<Signed15Fixed16Number>`
- Add black point compensation (`blackPointCompensation` on `ColorProfileTransform.create` and `buildTransformationsFromProfiles`), ported from iccDEV's CIccApplyBPC
- Support gray profiles: monochrome (gray TRC) profiles with an XYZ or Lab PCS in both directions, as in iccDEV, and gray LUT profiles
- Support LUTs with 1, 2 and 5 to 15 inputs (gray, two colour and n-colour devices up to 15 inks), with multilinear CLUT interpolation
- **Breaking**: PCS values at the ends of a chain use one encoding, whatever the profile: v4 Lab (L/100, (a+128)/255, (b+128)/255) and plain XYZ (D50 white at Y = 1). XYZ used to be scaled by 32768/65535, and lut16 profiles used the v2 Lab encoding
- Add `ColorProfileCmm.buildTransformationsFromProfiles`, which works out the direction of each profile as iccDEV does, so a chain needs only its profiles. A chain can go on after a device link: the next profile takes the device values the link gives, and the Lab or XYZ values of a link are PCS values, so an abstract profile can follow it, as in iccDEV
- **Breaking**: `buildTransformations` checks that transforms connect: PCS to PCS (with a conversion between their encodings, so only Lab and XYZ), or the same device space; anything else throws `BadSpaceLinkException`. Device Lab and XYZ values between two colour space profiles are no longer treated as PCS values
- A device link used from the PCS throws `BadSpaceLinkException`; an abstract profile is always used from PCS to PCS, in perceptual intent, as in iccDEV
- **Breaking**: malformed profiles now fail with the new `IccFormatException` (a `FormatException`) instead of `RangeError`, `StateError`, assertion errors or a plain `Exception`, and a profile valid but not supported fails with `UnsupportedProfileException`; a missing tag is a `MissingTagException`. `DataStream` checks every read against its length, and its constructor checks that offset and length fit in the data
- **Breaking**: `ColorProfile.findTag` returns a `ColorProfileUnknownTag` with the tag's bytes for tag types this library does not parse, instead of throwing. `ColorSpaceSignature` and `ColorProfileTagType` have an `unknown` value
- Counts, sizes and offsets read from a profile are checked before anything is allocated for them (a 132 byte file could allocate gigabytes), as are LUT channel counts, CLUT grid sizes and precision, and lut16 table sizes. Data that is not an ICC profile (no `acsp` signature) is refused. A tag is read only within its own size, and the texts of an `mluc` tag may not add up to more than the tag or 1 MiB, whichever is larger (records that share a text decode it once)
- With `useD2BTags`, a D2Bx/B2Dx tag this library cannot use (such as an iccMAX `mpet` tag) falls back to the A2Bx/B2Ax tags, as in iccDEV, instead of throwing
- A LUT whose channel counts do not match the colour spaces it connects is refused instead of crashing or giving garbage; `ColorProfileCmm.apply` checks that the source has enough values
- **Breaking**: `ColorProfileCmm.buildTransformations` no longer takes `usePCSConversions`. Setting it fed XYZ values to Lab profiles and the other way around; PCS conversions are now always made, as in iccDEV
- Lab to XYZ no longer clamps below the CIE linear segment: very dark saturated colours (for example L* 0 with b* > 0) keep their hue through a Lab to XYZ connection. iccDEV made the same change in its #3088
- Matrix/TRC profiles get the perceptual reference black in perceptual intent whatever their version, as in iccDEV (they have no perceptual rendering of their own)
- A matrix/TRC profile with a Lab PCS is refused in both directions (`BadSpaceLinkException`); a missing green or blue colorant is reported as such
- Fix lutAtoB/lutBtoA tags (`mAB `/`mBA `) reading their M curves as B curves: every v4 LUT with M curves, such as relative colorimetric sRGB v4, gave wrong colours
- Fix the alignment of the 4th and later curves of a lutAtoB/lutBtoA curve set
- Fix 4 input LUTs: a lutAtoB CMYK input crashed, and lut8/lut16 kept only 3 of the CLUT outputs (CMYK to CMYK device links lost K)
- Fix 3 input LUTs with fewer than 3 outputs (Lab to gray) crashing
- Apply the lut8/lut16 matrix to XYZ input, as the ICC specification says
- Fix a debug-mode assertion for a v2 CMYK profile alone in perceptual intent
- Fix one-entry gamma curves (`curv` with a u8Fixed8 gamma, as in many v2 RGB profiles) being treated as identity: matrix/TRC profiles such as Adobe RGB (1998) were converted as if linear
- Parametric curves no longer return NaN for input below their domain (a negative value under a fractional gamma counts as 0, as in iccDEV), guard `a = 0`, and use the power segment from `d` onwards as the specification says
- NaN input to a curve or a CLUT counts as 0 instead of 1 or a crash
- Parametric curves of an unknown function type read 4-byte parameters; a curve whose parameters do not fit in the tag throws the new `IccFormatException`

## 0.2.0

- Export more classes, update documentation. Fixes #20
- **Potentially breaking** ColorProfileMatrix.isIdentity is now a getter

## 0.1.5

- Add experimental support for relative colorimetric intent

## 0.1.4

- Fixed bug when reading XYZ tags when asserts are disabled

## 0.1.3

- Roll back dart 3.3 requirement
- Un-extension type the matrix as this causes issues on flutter web

## 0.1.2

- Added more tests and better error reporting

## 0.1.1

- Add missing support for PCS connection with target XYZ from lab

## 0.1.0

- Fixed issue where conversion from 3D lut would not always have the correct size

## 0.0.4

- Remove print statements again

## 0.0.3

- Remove print statements

## 0.0.2

- Don't require the final lutAToB curve to be aligned
- Add support for writing ICC profile back to bytes

## 0.0.1

- Initial version with support for a limited set of transformations
- Based on ICC version 4.4
