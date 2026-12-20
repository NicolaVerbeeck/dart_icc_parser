/// Enumerations for the CMM.
enum ColorProfileTransformType {
  transform3D,
  transform4D,

  /// 1, 2 or 5 to 15 inputs.
  transformND,
}

/// Which rendering intent to use
enum ColorProfileRenderingIntent {
  /// Perceptual: the A2B0 and B2A0 tags.
  perceptual(0, 0),

  /// Relative colorimetric: the A2B1 and B2A1 tags.
  icRelativeColorimetric(1, 1),

  /// Saturation: the A2B2 and B2A2 tags.
  saturation(2, 2),

  /// Absolute colorimetric: the relative colorimetric tags, with the PCS
  /// scaled from the PCS white to the media white point of the profile.
  icAbsoluteColorimetric(3, 1);

  /// The intent's number in ICC.1, as in a profile header.
  final int code;

  /// What to add to an A2B0, B2A0, D2B0 or B2D0 tag signature to get the tag
  /// of this intent.
  final int offset;

  const ColorProfileRenderingIntent(this.code, this.offset);
}

/// Which type of interpolation to use when using LUTs
enum ColorProfileInterpolation { linear, tetrahedral }

/// Which type of LUT to use
enum ColorProfileTransformLutType {
  color, // Only one for now
}

/// Which type of observer to use
enum ColorProfileStandardObserver { standardObserver1931TwoDegrees }

/// Which type of illuminant to use
enum ColorProfileIlluminant { illuminantD50 }
