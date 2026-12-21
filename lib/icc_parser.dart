/// Reads and writes ICC colour profiles (ICC.1, versions 2 and 4): the
/// header, the tag table and the tags.
///
/// ```dart
/// final profile = ColorProfile.parse(bytes);
/// print(profile.description);
/// final whitePoint = profile.findTag(ICCColorProfileTag.icSigMediaWhitePointTag);
/// ```
///
/// To convert colours with profiles, import
/// `package:icc_parser/icc_cmm.dart`, which also exports this library.
library;

export 'src/color_profile.dart';
export 'src/error.dart';
export 'src/types/color_profile_enums.dart';
export 'src/types/color_profile_header.dart';
export 'src/types/color_profile_matrix.dart';
export 'src/types/color_profile_primitives.dart';
export 'src/types/color_profile_tag_entry.dart';
export 'src/types/color_profile_tag_table.dart';
export 'src/types/tag/basic/color_profile_basic_tags.dart';
export 'src/types/tag/clut/color_profile_clut.dart';
export 'src/types/tag/color_profile_tag.dart';
export 'src/types/tag/color_profile_tag_type.dart';
export 'src/types/tag/color_profile_tags.dart';
export 'src/types/tag/color_profile_unknown_tag.dart';
export 'src/types/tag/curve/color_profile_curve.dart';
export 'src/types/tag/curve/color_profile_tag_curve.dart';
export 'src/types/tag/curve/color_profile_tag_parametric_curve.dart';
export 'src/types/tag/lut/color_profile_mbb.dart' show ColorProfileMBB;
export 'src/types/tag/lut/color_profile_tag_lut16.dart';
export 'src/types/tag/lut/color_profile_tag_lut8.dart';
export 'src/types/tag/lut/color_profile_tag_lut_a_to_b.dart';
export 'src/types/tag/lut/color_profile_tag_lut_b_to_a.dart';
export 'src/types/tag/named/color_profile_tag_named_color2.dart';
export 'src/types/tag/xyz/color_profile_xyz_tag.dart';
export 'src/utils/data_stream.dart';
