/// Enumerations for the CMM.
enum ColorProfileTransformType {
  transform3D,
  transform4D,

  /// 1, 2 or 5 to 15 inputs.
  transformND,
}

/// Which type of interpolation to use when using LUTs
enum ColorProfileInterpolation { linear, tetrahedral }

/// Which type of LUT to use
enum ColorProfileTransformLutType {
  /// The colour tags: A2Bx, B2Ax and the profile's other colour models.
  color,

  /// The gamut tag: from the PCS to one value, 0 for colours in gamut and
  /// more for colours out of gamut.
  gamut,

  /// The preview tags (pre0, pre1, pre2): from the PCS to the PCS, the
  /// colours as the device would reproduce them.
  preview,
}
