// Synthetic profiles for the golden tests. Each covers a combination of
// profile class, colour space and tag type for which iccDEV has no binary
// test profile. The LUT contents are sampled from smooth made-up models: they
// only need to be deterministic and non-trivial.

import 'dart:math' as math;
import 'dart:typed_data';

import '../../test/support/icc_profile_builder.dart';

/// All synthetic profiles by file name.
Map<String, Uint8List> syntheticProfiles() => {
  'v4-cmyk-mab.icc': _v4CmykMab(),
  'v4-gray-lut.icc': _v4GrayLut(),
  'v4-gray-trc.icc': _v4GrayTrc(),
  'v4-gray-trc-lab.icc': _v4GrayTrcLab(),
  'v2-rgb-lut16-xyz.icc': _v2RgbLut16Xyz(),
  'v2-rgb-lut8-xyz.icc': _v2RgbLut8Xyz(),
  'v4-rgb-mab-xyz.icc': _v4RgbMabXyz(),
  'v4-link-cmyk-cmyk.icc': _v4LinkCmykCmyk(),
  'v4-link-rgb-cmyk.icc': _v4LinkRgbCmyk(),
  'v2-link-rgb-xyz-lut16.icc': _v2LinkRgbLut16('XYZ '),
  'v2-link-rgb-lab-lut16.icc': _v2LinkRgbLut16('Lab '),
  'v4-abstract-lab.icc': _v4AbstractLab(),
  'v2-6clr-lut16.icc': _v26ClrLut16(),
  'v2-rgb-lut16-xyz-d65-header.icc': _v2RgbLut16D65Header('XYZ '),
  'v2-rgb-lut16-lab-d65-header.icc': _v2RgbLut16D65Header('Lab '),
  'v2-rgb-matrix-trc-no-wtpt.icc': _v2RgbMatrixTrcNoWtpt(),
  'v2-abstract-lab-lut16.icc': _v2AbstractLabLut16(),
  'v2-lab-space-lut16.icc': _v2LabSpaceLut16(),
  'v2-xyz-space-lut16.icc': _v2XyzSpaceLut16(),
  'v2-abstract-xyz-lut16.icc': _v2AbstractXyzLut16(),
};

const _paperWhite = [0.8900, 0.9230, 0.7520];

/// XYZ is encoded in LUTs as u1Fixed15: 1.0 is stored as 32768 / 65535.
const _xyzScale = 32768 / 65535;

/// sRGB colorants adapted to D50.
const _srgbToXyz = [
  0.4360747, 0.3850649, 0.1430804, //
  0.2225045, 0.7168786, 0.0606169, //
  0.0139322, 0.0971045, 0.7141733,
];

double _srgbToLinear(double v) =>
    v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

double _linearToSrgb(double v) => v <= 0.0031308
    ? v * 12.92
    : 1.055 * math.pow(v, 1 / 2.4).toDouble() - 0.055;

List<double> _invert3x3(List<double> m) {
  final det =
      m[0] * (m[4] * m[8] - m[5] * m[7]) -
      m[1] * (m[3] * m[8] - m[5] * m[6]) +
      m[2] * (m[3] * m[7] - m[4] * m[6]);
  return [
    (m[4] * m[8] - m[5] * m[7]) / det,
    (m[2] * m[7] - m[1] * m[8]) / det,
    (m[1] * m[5] - m[2] * m[4]) / det,
    (m[5] * m[6] - m[3] * m[8]) / det,
    (m[0] * m[8] - m[2] * m[6]) / det,
    (m[2] * m[3] - m[0] * m[5]) / det,
    (m[3] * m[7] - m[4] * m[6]) / det,
    (m[1] * m[6] - m[0] * m[7]) / det,
    (m[0] * m[4] - m[1] * m[3]) / det,
  ];
}

Uint8List _desc(int version, String text) => version >= 0x04000000
    ? mlucType([('en', 'US', text)])
    : textDescriptionType(text);

Uint8List _cprt(int version) => version >= 0x04000000
    ? mlucType([('en', 'US', 'No copyright, use freely')])
    : textType('No copyright, use freely');

void _common(IccProfileBuilder b, String description, List<double> white) {
  b
    ..add('desc', _desc(b.version, description))
    ..add('cprt', _cprt(b.version))
    ..add('wtpt', xyzType([white]));
}

double _clamp01(double v) => v.clamp(0.0, 1.0);

/// A made-up subtractive printer: CMYK in 0..1 to encoded PCS Lab.
List<double> _printerLab(List<double> cmyk, {double hueShift = 0}) {
  final c = cmyk[0];
  final m = cmyk[1];
  final y = cmyk[2];
  final k = cmyk[3];
  final dark = 1 - 0.9 * k;
  final r = (1 - 0.92 * c) * (1 - 0.12 * m) * (1 - 0.02 * y) * dark;
  final g = (1 - 0.30 * c) * (1 - 0.90 * m) * (1 - 0.06 * y) * dark;
  final bl = (1 - 0.12 * c) * (1 - 0.35 * m) * (1 - 0.88 * y) * dark;
  final lum = 0.25 * r + 0.62 * g + 0.13 * bl;
  final l = 4 + 91 * math.pow(lum, 0.45).toDouble();
  final a = 95 * (r - g) + hueShift;
  final b = 80 * (g - bl) - 2;
  return [
    for (final v in labToPcs(l, a.clamp(-120.0, 120.0), b.clamp(-120.0, 120.0)))
      _clamp01(v),
  ];
}

/// A made-up separation: encoded PCS Lab to CMYK.
List<double> _separation(List<double> pcs, {double gcr = 0.5}) {
  final lab = pcsToLab(pcs);
  final l = lab[0] / 100;
  final a = lab[1] / 128;
  final b = lab[2] / 128;
  final grey = 1 - l;
  final c = _clamp01(grey * 0.85 + math.max(0, -a) * 0.6 - b * 0.1);
  final m = _clamp01(
    grey * 0.80 + math.max(0, a) * 0.7 + math.max(0, -b) * 0.1,
  );
  final y = _clamp01(grey * 0.80 + math.max(0, b) * 0.8 + a * 0.05);
  final k = _clamp01((grey - 0.35) * 1.4 * gcr * 2);
  return [c, m, y, k];
}

Uint8List _v4CmykMab() {
  final b = IccProfileBuilder(
    deviceClass: 'prtr',
    colorSpace: 'CMYK',
    pcs: 'Lab ',
  );
  _common(b, 'Synthetic v4 CMYK lutAtoB/lutBtoA', _paperWhite);
  // The three intents differ slightly so that the right tag must be picked.
  const shifts = [0.0, 4.0, -6.0];
  final aCurves = [
    paraType(0, [1.1]),
    paraType(0, [0.95]),
    curvSampled(64, (x) => math.pow(x, 1.05).toDouble()),
    paraType(2, [1.2, 0.9, 0.1, 0.0]),
  ];
  for (var intent = 0; intent < 3; ++intent) {
    b.add(
      'A2B$intent',
      lutAToBType(
        inputChannels: 4,
        outputChannels: 3,
        aCurves: aCurves,
        clut: Clut.sample(
          [7, 7, 7, 7],
          3,
          (cmyk) => _printerLab(cmyk, hueShift: shifts[intent]),
        ),
        mCurves: [
          paraType(0, [1.02]),
          curvIdentityType(),
          paraType(3, [1.0, 0.98, 0.01, 1.0, 0.0]),
        ],
        matrix: [
          0.98, 0.01, 0.0, //
          0.0, 0.99, 0.01, //
          0.01, 0.0, 0.97, //
          0.01, 0.002, 0.012,
        ],
        bCurves: [
          curvSampled(256, (x) => math.pow(x, 0.98).toDouble()),
          curvIdentityType(),
          curvIdentityType(),
        ],
      ),
    );
    b.add(
      'B2A$intent',
      lutBToAType(
        inputChannels: 3,
        outputChannels: 4,
        bCurves: [
          curvSampled(256, (x) => math.pow(x, 1.03).toDouble()),
          curvIdentityType(),
          curvIdentityType(),
        ],
        matrix: [
          1.01, 0.0, 0.0, //
          0.0, 0.98, 0.02, //
          0.0, 0.02, 0.98, //
          -0.005, 0.0, 0.0,
        ],
        mCurves: [
          paraType(0, [0.97]),
          curvIdentityType(),
          curvIdentityType(),
        ],
        clut: Clut.sample(
          [9, 9, 9],
          4,
          (pcs) => _separation(pcs, gcr: 0.3 + 0.2 * intent),
        ),
        // The relative colorimetric table uses an 8 bit CLUT.
        clutPrecision: intent == 1 ? 1 : 2,
        aCurves: [
          curvIdentityType(),
          paraType(0, [1.08]),
          curvSampled(128, (x) => math.pow(x, 0.92).toDouble()),
          curvIdentityType(),
        ],
      ),
    );
  }
  b
    ..add(
      'gamt',
      lutBToAType(
        inputChannels: 3,
        outputChannels: 1,
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        clut: Clut.sample([9, 9, 9], 1, (pcs) {
          final lab = pcsToLab(pcs);
          final chroma = math.sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
          return [_clamp01((chroma - 70) / 60)];
        }),
        aCurves: [curvIdentityType()],
      ),
    )
    ..add(
      'pre0',
      lutBToAType(
        inputChannels: 3,
        outputChannels: 3,
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        clut: Clut.sample([9, 9, 9], 3, (pcs) {
          final lab = pcsToLab(pcs);
          return labToPcs(lab[0] * 0.9 + 4, lab[1] * 0.8, lab[2] * 0.8);
        }),
        aCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      ),
    )
    ..share('pre1', 'pre0')
    ..share('pre2', 'pre0');
  return b.build();
}

Uint8List _v4GrayLut() {
  final b = IccProfileBuilder(
    deviceClass: 'prtr',
    colorSpace: 'GRAY',
    pcs: 'Lab ',
  );
  _common(b, 'Synthetic v4 gray lutAtoB/lutBtoA', _paperWhite);
  b
    // Required for gray output profiles; the LUTs take precedence.
    ..add('kTRC', paraType(0, [1.8]))
    ..add(
      'A2B0',
      lutAToBType(
        inputChannels: 1,
        outputChannels: 3,
        aCurves: [
          paraType(0, [1.2]),
        ],
        clut: Clut.sample([17], 3, (g) {
          final ink = g[0];
          return labToPcs(
            96 - 88 * math.pow(ink, 0.8).toDouble(),
            -1 + 2 * ink,
            -3 + 4 * ink,
          );
        }),
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      ),
    )
    ..add(
      'B2A0',
      lutBToAType(
        inputChannels: 3,
        outputChannels: 1,
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        clut: Clut.sample([9, 9, 9], 1, (pcs) {
          final lab = pcsToLab(pcs);
          return [_clamp01(1 - lab[0] / 100 + lab[1] / 1000)];
        }),
        aCurves: [
          paraType(0, [0.9]),
        ],
      ),
    );
  return b.build();
}

Uint8List _v4GrayTrc() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'GRAY',
    pcs: 'XYZ ',
  );
  _common(b, 'Synthetic v4 gray TRC, XYZ PCS', d50);
  b.add('kTRC', srgbParaType());
  return b.build();
}

Uint8List _v4GrayTrcLab() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'GRAY',
    pcs: 'Lab ',
  );
  _common(b, 'Synthetic v4 gray TRC, Lab PCS', d50);
  b.add('kTRC', curvGammaType(2.2));
  return b.build();
}

Uint8List _v2RgbLut16Xyz() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: 'XYZ ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 RGB lut16, XYZ PCS', d50);
  final toLinear = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 1024; ++n) _srgbToLinear(n / 1023)],
  ];
  final toSrgb = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 4096; ++n) _linearToSrgb(n / 4095)],
  ];
  final inverse = _invert3x3(_srgbToXyz);
  b
    ..add(
      'A2B0',
      lut16Type(
        // The input is not XYZ, so the matrix must be ignored.
        matrix: [0.5, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.5],
        inputTables: toLinear,
        clut: Clut.sample([2, 2, 2], 3, (rgb) {
          return [
            for (var i = 0; i < 3; ++i)
              (_srgbToXyz[i * 3] * rgb[0] +
                      _srgbToXyz[i * 3 + 1] * rgb[1] +
                      _srgbToXyz[i * 3 + 2] * rgb[2]) *
                  _xyzScale,
          ];
        }),
      ),
    )
    ..add(
      'B2A0',
      lut16Type(
        // The input is XYZ: the matrix turns encoded XYZ into linear RGB.
        matrix: [for (final v in inverse) v / _xyzScale],
        inputTables: toSrgb,
        clut: Clut.sample([2, 2, 2], 3, (rgb) => rgb),
      ),
    );
  return b.build();
}

/// The lut8 counterpart of [_v2RgbLut16Xyz]: the matrix of a lut8 tag also
/// applies to XYZ input only.
Uint8List _v2RgbLut8Xyz() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: 'XYZ ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 RGB lut8, XYZ PCS', d50);
  final toLinear = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 256; ++n) _srgbToLinear(n / 255)],
  ];
  final toSrgb = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 256; ++n) _linearToSrgb(n / 255)],
  ];
  final inverse = _invert3x3(_srgbToXyz);
  b
    ..add(
      'A2B0',
      lut8Type(
        // The input is not XYZ, so the matrix must be ignored.
        matrix: [0.5, 0.0, 0.0, 0.0, 0.5, 0.0, 0.0, 0.0, 0.5],
        inputTables: toLinear,
        clut: Clut.sample([2, 2, 2], 3, (rgb) {
          return [
            for (var i = 0; i < 3; ++i)
              (_srgbToXyz[i * 3] * rgb[0] +
                      _srgbToXyz[i * 3 + 1] * rgb[1] +
                      _srgbToXyz[i * 3 + 2] * rgb[2]) *
                  _xyzScale,
          ];
        }),
      ),
    )
    ..add(
      'B2A0',
      lut8Type(
        // The input is XYZ: the matrix turns encoded XYZ into linear RGB.
        matrix: [for (final v in inverse) v / _xyzScale],
        inputTables: toSrgb,
        clut: Clut.sample([2, 2, 2], 3, (rgb) => rgb),
      ),
    );
  return b.build();
}

Uint8List _v4RgbMabXyz() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: 'XYZ ',
  );
  _common(b, 'Synthetic v4 RGB lutAtoB matrix, XYZ PCS', d50);
  final inverse = _invert3x3(_srgbToXyz);
  b
    ..add(
      'A2B0',
      lutAToBType(
        inputChannels: 3,
        outputChannels: 3,
        mCurves: [srgbParaType(), srgbParaType(), srgbParaType()],
        matrix: [
          for (final v in _srgbToXyz) v * _xyzScale,
          0, 0, 0, //
        ],
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      ),
    )
    ..add(
      'B2A0',
      lutBToAType(
        inputChannels: 3,
        outputChannels: 3,
        bCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
        matrix: [
          for (final v in inverse) v / _xyzScale,
          0, 0, 0, //
        ],
        mCurves: [for (var i = 0; i < 3; ++i) curvSampled(4096, _linearToSrgb)],
      ),
    );
  return b.build();
}

Uint8List _v4LinkCmykCmyk() {
  final b = IccProfileBuilder(
    deviceClass: 'link',
    colorSpace: 'CMYK',
    pcs: 'CMYK',
  );
  b
    ..add('desc', _desc(b.version, 'Synthetic v4 CMYK to CMYK lut16 link'))
    ..add('cprt', _cprt(b.version))
    ..add('pseq', pseqType(['Source', 'Destination'], v4: true))
    ..add(
      'A2B0',
      lut16Type(
        inputTables: [
          for (var i = 0; i < 4; ++i)
            [
              for (var n = 0; n < 256; ++n)
                math.pow(n / 255, 1 + i * 0.05).toDouble(),
            ],
        ],
        clut: Clut.sample([7, 7, 7, 7], 4, (cmyk) {
          final k = cmyk[3];
          final grey = [cmyk[0], cmyk[1], cmyk[2]].reduce(math.min);
          return [
            _clamp01(cmyk[0] * 0.92 - grey * 0.2),
            _clamp01(cmyk[1] * 0.95 - grey * 0.2),
            _clamp01(cmyk[2] * 0.9 - grey * 0.2),
            _clamp01(k * 0.85 + grey * 0.3),
          ];
        }),
        outputTables: [
          for (var i = 0; i < 4; ++i)
            [for (var n = 0; n < 256; ++n) math.pow(n / 255, 0.97).toDouble()],
        ],
      ),
    );
  return b.build();
}

Uint8List _v4LinkRgbCmyk() {
  final b = IccProfileBuilder(
    deviceClass: 'link',
    colorSpace: 'RGB ',
    pcs: 'CMYK',
  );
  b
    ..add('desc', _desc(b.version, 'Synthetic v4 RGB to CMYK lutAtoB link'))
    ..add('cprt', _cprt(b.version))
    ..add('pseq', pseqType(['Source', 'Destination'], v4: true))
    ..add(
      'A2B0',
      lutAToBType(
        inputChannels: 3,
        outputChannels: 4,
        aCurves: [
          paraType(0, [1.1]),
          paraType(0, [1.0]),
          paraType(0, [0.9]),
        ],
        clut: Clut.sample([9, 9, 9], 4, (rgb) {
          final c = 1 - rgb[0];
          final m = 1 - rgb[1];
          final y = 1 - rgb[2];
          final k = math.min(c, math.min(m, y)) * 0.8;
          return [_clamp01(c - k), _clamp01(m - k), _clamp01(y - k), k];
        }),
        bCurves: [
          curvIdentityType(),
          paraType(0, [1.05]),
          curvIdentityType(),
          curvSampled(32, (x) => math.pow(x, 0.9).toDouble()),
        ],
      ),
    );
  return b.build();
}

/// A CLUT from linear sRGB to [pcs], Lab or XYZ, as a lut16 holds them: Lab
/// in the v2 encoding and XYZ as u1Fixed15.
Clut _linearRgbClut(String pcs) {
  double f(double t) => t > 216 / 24389
      ? math.pow(t, 1 / 3).toDouble()
      : (24389 / 27 * t + 16) / 116;
  return Clut.sample([9, 9, 9], 3, (rgb) {
    final xyz = [
      for (var i = 0; i < 3; ++i)
        _srgbToXyz[i * 3] * rgb[0] +
            _srgbToXyz[i * 3 + 1] * rgb[1] +
            _srgbToXyz[i * 3 + 2] * rgb[2],
    ];
    if (pcs == 'XYZ ') return [for (final v in xyz) v * _xyzScale];
    final fx = f(xyz[0] / d50[0]);
    final fy = f(xyz[1] / d50[1]);
    final fz = f(xyz[2] / d50[2]);
    return [
      for (final v in labToPcs(116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)))
        _clamp01(v * 65280 / 65535),
    ];
  });
}

/// A v2 device link from RGB to [destination], Lab or XYZ: the values it
/// gives are encoded as PCS values.
Uint8List _v2LinkRgbLut16(String destination) {
  final b = IccProfileBuilder(
    deviceClass: 'link',
    colorSpace: 'RGB ',
    pcs: destination,
    version: 0x02400000,
  );
  final toLinear = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 256; ++n) _srgbToLinear(n / 255)],
  ];
  b
    ..add(
      'desc',
      _desc(b.version, 'Synthetic v2 RGB to ${destination.trim()} lut16 link'),
    )
    ..add('cprt', _cprt(b.version))
    ..add('pseq', pseqType(['Source', 'Destination'], v4: false))
    ..add(
      'A2B0',
      lut16Type(inputTables: toLinear, clut: _linearRgbClut(destination)),
    );
  return b.build();
}

Uint8List _v4AbstractLab() {
  final b = IccProfileBuilder(
    deviceClass: 'abst',
    colorSpace: 'Lab ',
    pcs: 'Lab ',
  );
  _common(b, 'Synthetic v4 abstract Lab profile', d50);
  b.add(
    'A2B0',
    lutAToBType(
      inputChannels: 3,
      outputChannels: 3,
      aCurves: [curvIdentityType(), curvIdentityType(), curvIdentityType()],
      clut: Clut.sample([9, 9, 9], 3, (pcs) {
        final lab = pcsToLab(pcs);
        // Warm the image up a little and lift the shadows.
        return labToPcs(
          lab[0] * 0.94 + 4,
          lab[1] * 0.92 + 3,
          lab[2] * 0.92 + 6,
        );
      }),
      bCurves: [
        paraType(0, [1.02]),
        curvIdentityType(),
        curvIdentityType(),
      ],
    ),
  );
  return b.build();
}

Uint8List _v26ClrLut16() {
  final b = IccProfileBuilder(
    deviceClass: 'prtr',
    colorSpace: '6CLR',
    pcs: 'Lab ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 six colour lut16', _paperWhite);
  for (var intent = 0; intent < 2; ++intent) {
    b
      ..add(
        'A2B$intent',
        lut16Type(
          clut: Clut.sample([4, 4, 4, 4, 4, 4], 3, (ink) {
            // CMYK plus orange and green inks.
            final cmyk = [
              _clamp01(ink[0] + ink[5] * 0.6),
              _clamp01(ink[1] + ink[4] * 0.5),
              _clamp01(ink[2] + ink[4] * 0.9 + ink[5] * 0.7),
              ink[3],
            ];
            return _printerLab(cmyk, hueShift: intent * 3.0);
          }),
          outputEntries: 2,
        ),
      )
      ..add(
        'B2A$intent',
        lut16Type(
          inputEntries: 2,
          clut: Clut.sample([9, 9, 9], 6, (pcs) {
            final cmyk = _separation(pcs, gcr: 0.4);
            final lab = pcsToLab(pcs);
            final orange = _clamp01((lab[1] + lab[2]) / 200);
            final green = _clamp01((lab[2] - lab[1]) / 200);
            return [...cmyk, orange, green];
          }),
          outputEntries: 2,
        ),
      );
  }
  b
    ..share('A2B2', 'A2B0')
    ..share('B2A2', 'B2A0')
    ..add(
      'gamt',
      lut16Type(
        inputEntries: 2,
        outputEntries: 2,
        clut: Clut.sample([9, 9, 9], 1, (pcs) {
          final lab = pcsToLab(pcs);
          final chroma = math.sqrt(lab[1] * lab[1] + lab[2] * lab[2]);
          return [_clamp01((chroma - 80) / 50)];
        }),
      ),
    );
  return b.build();
}

/// A v2 RGB profile whose header illuminant is D65, which it should not be:
/// profiles below version 5 are converted with D50 all the same. Its media
/// white point is not D50 either, so absolute colorimetric intent scales.
Uint8List _v2RgbLut16D65Header(String pcs) {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: pcs,
    version: 0x02400000,
    illuminant: const [0.9505, 1.0, 1.089],
  );
  _common(b, 'Synthetic v2 RGB lut16, ${pcs.trim()} PCS, D65 header', [
    0.9,
    0.95,
    1.0,
  ]);
  final toLinear = [
    for (var i = 0; i < 3; ++i)
      [for (var n = 0; n < 256; ++n) _srgbToLinear(n / 255)],
  ];
  b
    ..add('A2B0', lut16Type(inputTables: toLinear, clut: _linearRgbClut(pcs)))
    ..add(
      'B2A0',
      lut16Type(
        clut: Clut.sample(
          [9, 9, 9],
          3,
          (v) => [
            _clamp01(v[0] * 0.9 + v[1] * 0.1),
            _clamp01(v[1] * 0.95),
            _clamp01(v[2] * 0.85 + v[0] * 0.1),
          ],
        ),
      ),
    );
  return b.build();
}

/// A v2 matrix/TRC profile without the media white point tag it should
/// have: absolute colorimetric intent then uses the header illuminant.
Uint8List _v2RgbMatrixTrcNoWtpt() {
  final b = IccProfileBuilder(
    deviceClass: 'mntr',
    colorSpace: 'RGB ',
    pcs: 'XYZ ',
    version: 0x02400000,
  );
  List<double> colorant(int column) => [
    for (var row = 0; row < 3; ++row) _srgbToXyz[row * 3 + column],
  ];
  b
    ..add('desc', _desc(b.version, 'Synthetic v2 RGB matrix/TRC, no wtpt'))
    ..add('cprt', _cprt(b.version))
    ..add('rXYZ', xyzType([colorant(0)]))
    ..add('gXYZ', xyzType([colorant(1)]))
    ..add('bXYZ', xyzType([colorant(2)]))
    ..add('rTRC', curvGammaType(2.2))
    ..share('gTRC', 'rTRC')
    ..share('bTRC', 'rTRC');
  return b.build();
}

/// A v2 abstract profile with a lut16, whose Lab uses the v2 encoding.
Uint8List _v2AbstractLabLut16() {
  final b = IccProfileBuilder(
    deviceClass: 'abst',
    colorSpace: 'Lab ',
    pcs: 'Lab ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 abstract Lab lut16', d50);
  b.add(
    'A2B0',
    lut16Type(
      clut: Clut.sample([9, 9, 9], 3, (pcs) {
        final lab = pcsToLab(pcs);
        // A sepia tone.
        return [
          for (final v in labToPcs(
            lab[0] * 0.95 + 3,
            lab[1] * 0.3 + 8,
            lab[2] * 0.3 + 18,
          ))
            _clamp01(v),
        ];
      }),
    ),
  );
  return b.build();
}

/// A v2 colour space profile whose device data are Lab values.
Uint8List _v2LabSpaceLut16() {
  final b = IccProfileBuilder(
    deviceClass: 'spac',
    colorSpace: 'Lab ',
    pcs: 'Lab ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 Lab colour space lut16', d50);
  b
    ..add(
      'A2B0',
      lut16Type(
        clut: Clut.sample(
          [9, 9, 9],
          3,
          (lab) => [lab[0] * 0.9 + 0.05, lab[1] * 0.95 + 0.02, lab[2]],
        ),
      ),
    )
    ..add(
      'B2A0',
      lut16Type(
        clut: Clut.sample(
          [9, 9, 9],
          3,
          (pcs) => [
            _clamp01((pcs[0] - 0.05) / 0.9),
            _clamp01((pcs[1] - 0.02) / 0.95),
            pcs[2],
          ],
        ),
      ),
    );
  return b.build();
}

/// A v2 colour space profile whose device data are XYZ values, in the LUT
/// encoding (u1Fixed15: 1.0 is stored as 32768 / 65535).
Uint8List _v2XyzSpaceLut16() {
  final b = IccProfileBuilder(
    deviceClass: 'spac',
    colorSpace: 'XYZ ',
    pcs: 'XYZ ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 XYZ colour space lut16', d50);
  b
    ..add(
      'A2B0',
      lut16Type(
        clut: Clut.sample(
          [9, 9, 9],
          3,
          (xyz) => [xyz[0] * 0.9, xyz[1] * 0.95, _clamp01(xyz[2] * 1.05)],
        ),
      ),
    )
    ..add(
      'B2A0',
      lut16Type(
        clut: Clut.sample(
          [9, 9, 9],
          3,
          (xyz) => [
            _clamp01(xyz[0] / 0.9),
            _clamp01(xyz[1] / 0.95),
            xyz[2] / 1.05,
          ],
        ),
      ),
    );
  return b.build();
}

/// A v2 abstract profile with XYZ values: PCS XYZ on both sides, so the
/// lut16 matrix applies to its input.
Uint8List _v2AbstractXyzLut16() {
  final b = IccProfileBuilder(
    deviceClass: 'abst',
    colorSpace: 'XYZ ',
    pcs: 'XYZ ',
    version: 0x02400000,
  );
  _common(b, 'Synthetic v2 abstract XYZ lut16', d50);
  b.add(
    'A2B0',
    lut16Type(
      matrix: [0.95, 0.05, 0.0, 0.0, 1.0, 0.0, 0.0, 0.05, 0.9],
      // Dim and warm.
      clut: Clut.sample(
        [9, 9, 9],
        3,
        (xyz) => [xyz[0] * 0.92, xyz[1] * 0.9, xyz[2] * 0.75],
      ),
    ),
  );
  return b.build();
}
