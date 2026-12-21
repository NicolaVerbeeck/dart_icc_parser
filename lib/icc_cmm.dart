/// Converts colours with ICC profiles: a colour management module (CMM)
/// ported from iccDEV, the ICC's reference implementation.
///
/// ```dart
/// final cmm = ColorProfileCmm();
/// final steps = cmm.buildTransformationsFromProfiles([cmykProfile, rgbProfile]);
/// final rgb = cmm.apply(steps, Float64List.fromList([0.1, 0.2, 0.3, 0.4]));
/// ```
///
/// This library also exports `package:icc_parser/icc_parser.dart`, which
/// reads the profiles.
library;

export 'icc_parser.dart';
export 'src/cmm/color_profile_cmm.dart';
export 'src/cmm/color_profile_named_colors.dart';
export 'src/cmm/color_profile_transform.dart' show ColorProfileTransform;
export 'src/cmm/enums.dart';
export 'src/cmm/errors.dart';
