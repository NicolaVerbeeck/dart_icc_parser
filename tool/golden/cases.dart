// The golden cases: which profile chains to run through iccDEV, with which
// intents and inputs. See generate.dart.

/// One profile in a chain.
class GoldenStep {
  /// Path of the profile, relative to the repository root.
  final String profile;

  /// iccApplyNamedCmm rendering intent code: 0-3, plus 20 for preview,
  /// 30 for gamut, 40 for black point compensation.
  final int intent;

  /// Whether the profile is used in its input direction (device to PCS).
  /// iccDEV derives this the same way: the first profile is an input unless
  /// the data is PCS data, the next ones alternate, and an abstract profile
  /// is always an input.
  final bool isInput;

  /// Creates a step.
  const GoldenStep(this.profile, this.intent, {required this.isInput});
}

/// A chain of profiles applied to one set of inputs.
class GoldenCase {
  /// Unique id, used in test names.
  final String id;

  /// The profiles in order.
  final List<GoldenStep> steps;

  /// The colour space of the input values: a key of [goldenInputs].
  final String inputSpace;

  /// Interpolation: `tetrahedral` or `linear`.
  final String interpolation;

  /// Creates a case.
  const GoldenCase(
    this.id,
    this.steps,
    this.inputSpace, {
    this.interpolation = 'tetrahedral',
  });
}

const _srgb = 'test/resources/sRGB_v4_ICC_preference.icc';
const _japan = 'test/resources/JapanColor2011Coated.icc';

String _iccdev(String name) => 'test/resources/iccdev/$name';

String _golden(String name) => 'test/resources/golden/$name';

/// Profiles, their data colour space and PCS, and the intents to test.
class _Profile {
  final String name;
  final String path;
  final String space;
  final String pcs;
  final List<int> inputIntents;
  final List<int> outputIntents;

  const _Profile(
    this.name,
    this.path,
    this.space,
    this.pcs, {
    required this.inputIntents,
    required this.outputIntents,
  });
}

final _profiles = [
  const _Profile(
    'srgb-v4',
    _srgb,
    'RGB ',
    'Lab ',
    inputIntents: [0, 1, 2, 3],
    outputIntents: [0, 1, 2, 3],
  ),
  const _Profile(
    'japancolor',
    _japan,
    'CMYK',
    'Lab ',
    inputIntents: [0, 1, 2, 3],
    outputIntents: [0, 1, 2, 3],
  ),
  for (final gamma in ['1.0000000000', '1.796875', '2.20703125', '2.3984375'])
    _Profile(
      'gamma-$gamma',
      _iccdev('gamma-$gamma.icc'),
      'RGB ',
      'XYZ ',
      inputIntents: [1],
      outputIntents: [1],
    ),
  _Profile(
    'para-gamma-2.4',
    _iccdev('para-gamma-2.4.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [0, 1, 3, 41],
    outputIntents: [0, 1, 41],
  ),
  _Profile(
    'lcd-display',
    _iccdev('v5dspobs-lcddisplay.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [1, 3],
    outputIntents: [1, 3],
  ),
  _Profile(
    'v2-rgb-matrix-trc',
    _iccdev('v2RgbMatrixTRC.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [0, 1, 3, 41],
    outputIntents: [0, 1, 41],
  ),
  _Profile(
    'v2-gray-trc',
    _iccdev('v2GrayTRC.icc'),
    'GRAY',
    'XYZ ',
    inputIntents: [0, 1, 3],
    outputIntents: [1],
  ),
  _Profile(
    'v2-gray-trc-lab',
    _iccdev('v2GrayTRCLab.icc'),
    'GRAY',
    'Lab ',
    inputIntents: [0, 1, 3],
    outputIntents: [1],
  ),
  _Profile(
    'v2-rgb-lut8',
    _iccdev('v2RgbLut8.icc'),
    'RGB ',
    'Lab ',
    inputIntents: [0, 1],
    outputIntents: [0, 1],
  ),
  _Profile(
    'v2-cmyk-lut16',
    _iccdev('v2CmykLut16.icc'),
    'CMYK',
    'Lab ',
    inputIntents: [0, 1, 2, 3],
    outputIntents: [0, 1, 2, 3],
  ),
  _Profile(
    'v4-cmyk-mab',
    _golden('v4-cmyk-mab.icc'),
    'CMYK',
    'Lab ',
    inputIntents: [0, 1, 2, 3],
    outputIntents: [0, 1, 2, 3],
  ),
  _Profile(
    'v4-gray-lut',
    _golden('v4-gray-lut.icc'),
    'GRAY',
    'Lab ',
    inputIntents: [0, 1],
    outputIntents: [0],
  ),
  _Profile(
    'v4-gray-trc',
    _golden('v4-gray-trc.icc'),
    'GRAY',
    'XYZ ',
    inputIntents: [1],
    outputIntents: [1],
  ),
  _Profile(
    'v4-gray-trc-lab',
    _golden('v4-gray-trc-lab.icc'),
    'GRAY',
    'Lab ',
    inputIntents: [1],
    outputIntents: [1],
  ),
  _Profile(
    'v2-rgb-lut16-xyz',
    _golden('v2-rgb-lut16-xyz.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [0],
    outputIntents: [0],
  ),
  _Profile(
    'v2-rgb-lut8-xyz',
    _golden('v2-rgb-lut8-xyz.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [0],
    outputIntents: [0],
  ),
  _Profile(
    'v4-rgb-mab-xyz',
    _golden('v4-rgb-mab-xyz.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [0],
    outputIntents: [0],
  ),
  _Profile(
    'v2-6clr-lut16',
    _golden('v2-6clr-lut16.icc'),
    '6CLR',
    'Lab ',
    inputIntents: [0, 1],
    outputIntents: [0, 1],
  ),
  // Profiles that are not as they should be: a header illuminant other than
  // D50, and no media white point tag.
  _Profile(
    'v2-rgb-d65-header-xyz',
    _golden('v2-rgb-lut16-xyz-d65-header.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [1, 3],
    outputIntents: [1, 3],
  ),
  _Profile(
    'v2-rgb-d65-header-lab',
    _golden('v2-rgb-lut16-lab-d65-header.icc'),
    'RGB ',
    'Lab ',
    inputIntents: [1, 3],
    outputIntents: [1, 3],
  ),
  _Profile(
    'v2-rgb-no-wtpt',
    _golden('v2-rgb-matrix-trc-no-wtpt.icc'),
    'RGB ',
    'XYZ ',
    inputIntents: [3],
    outputIntents: [3],
  ),
  _Profile(
    'v2-lab-space',
    _golden('v2-lab-space-lut16.icc'),
    'Lab ',
    'Lab ',
    inputIntents: [0, 1],
    outputIntents: [],
  ),
  _Profile(
    'v2-xyz-space',
    _golden('v2-xyz-space-lut16.icc'),
    'XYZ ',
    'XYZ ',
    inputIntents: [0, 1],
    outputIntents: [],
  ),
];

_Profile _p(String name) => _profiles.firstWhere((p) => p.name == name);

const _intentNames = {
  0: 'perceptual',
  1: 'relative',
  2: 'saturation',
  3: 'absolute',
  20: 'preview-perceptual',
  21: 'preview-relative',
  23: 'preview-absolute',
  30: 'gamut',
  33: 'gamut-absolute',
  40: 'perceptual-bpc',
  41: 'relative-bpc',
};

String _intent(int intent) => _intentNames[intent]!;

GoldenCase _chain(
  List<String> names,
  int intent, {
  String interpolation = 'tetrahedral',
}) {
  final profiles = names.map(_p).toList();
  return GoldenCase(
    '${names.join('>')}.${_intent(intent)}'
    '${interpolation == 'linear' ? '.linear' : ''}',
    [
      GoldenStep(profiles.first.path, intent, isInput: true),
      for (final p in profiles.skip(1))
        GoldenStep(p.path, intent, isInput: false),
    ],
    profiles.first.space,
    interpolation: interpolation,
  );
}

/// All golden cases.
final List<GoldenCase> goldenCases = [
  // One profile, device to PCS.
  for (final p in _profiles)
    for (final intent in p.inputIntents)
      GoldenCase('${p.name}.toPcs.${_intent(intent)}', [
        GoldenStep(p.path, intent, isInput: true),
      ], p.space),
  // One profile, PCS to device.
  for (final p in _profiles)
    for (final intent in p.outputIntents)
      GoldenCase('${p.name}.fromPcs.${_intent(intent)}', [
        GoldenStep(p.path, intent, isInput: false),
      ], p.pcs),
  // Linear interpolation through the LUT kinds.
  for (final name in [
    'srgb-v4',
    'japancolor',
    'v4-cmyk-mab',
    'v2-6clr-lut16',
    'v4-gray-lut',
  ])
    GoldenCase(
      '$name.toPcs.perceptual.linear',
      [GoldenStep(_p(name).path, 0, isInput: true)],
      _p(name).space,
      interpolation: 'linear',
    ),
  GoldenCase(
    'v4-cmyk-mab.fromPcs.relative.linear',
    [GoldenStep(_p('v4-cmyk-mab').path, 1, isInput: false)],
    'Lab ',
    interpolation: 'linear',
  ),

  // Device to device.
  for (final intent in [0, 1, 2, 3, 40, 41])
    _chain(['srgb-v4', 'japancolor'], intent),
  _chain(['srgb-v4', 'japancolor'], 0, interpolation: 'linear'),
  for (final intent in [0, 1, 3, 41]) _chain(['japancolor', 'srgb-v4'], intent),
  for (final intent in [0, 1])
    _chain(['para-gamma-2.4', 'v2-cmyk-lut16'], intent),
  for (final intent in [0, 1, 2, 3, 41])
    _chain(['v2-rgb-matrix-trc', 'v4-cmyk-mab'], intent),
  for (final intent in [0, 1, 3]) _chain(['v4-cmyk-mab', 'srgb-v4'], intent),
  _chain(['gamma-2.20703125', 'gamma-1.796875'], 1),
  for (final intent in [1, 3]) _chain(['lcd-display', 'srgb-v4'], intent),
  _chain(['v2-gray-trc', 'srgb-v4'], 1),
  _chain(['srgb-v4', 'v4-gray-lut'], 0),
  _chain(['v4-gray-trc', 'v4-gray-trc-lab'], 1),
  _chain(['japancolor', 'v2-gray-trc-lab'], 1),
  _chain(['srgb-v4', 'v2-6clr-lut16'], 0),
  _chain(['v2-6clr-lut16', 'srgb-v4'], 0),
  _chain(['v2-rgb-lut16-xyz', 'japancolor'], 0),
  _chain(['v4-rgb-mab-xyz', 'v2-rgb-matrix-trc'], 0),
  // Through the lut16 matrix, which applies to XYZ input only.
  _chain(['v4-rgb-mab-xyz', 'v2-rgb-lut16-xyz'], 1),
  // Through the lut8 matrix, which also applies to XYZ input only.
  _chain(['v4-rgb-mab-xyz', 'v2-rgb-lut8-xyz'], 1),
  _chain(['v2-rgb-lut8', 'v2-cmyk-lut16'], 1),
  // A header illuminant other than D50 changes nothing below version 5:
  // through the Lab to XYZ and v2 to v4 Lab conversions of the PCS.
  for (final intent in [1, 3]) ...[
    _chain(['v2-rgb-d65-header-lab', 'srgb-v4'], intent),
    _chain(['v2-rgb-d65-header-lab', 'v2-rgb-matrix-trc'], intent),
    _chain(['srgb-v4', 'v2-rgb-d65-header-xyz'], intent),
    _chain(['v2-rgb-no-wtpt', 'srgb-v4'], intent),
  ],
  // Black point compensation with the other kinds of black point: gray,
  // n-colour and matrix/TRC profiles, and a LUT profile with an XYZ PCS.
  _chain(['japancolor', 'v2-rgb-matrix-trc'], 41),
  _chain(['v2-gray-trc', 'srgb-v4'], 41),
  _chain(['srgb-v4', 'v2-gray-trc-lab'], 41),
  _chain(['srgb-v4', 'v4-gray-lut'], 40),
  _chain(['v2-6clr-lut16', 'srgb-v4'], 41),
  _chain(['srgb-v4', 'v2-6clr-lut16'], 41),
  _chain(['srgb-v4', 'v2-rgb-lut16-xyz'], 41),
  _chain(['v2-rgb-lut16-xyz', 'japancolor'], 40),

  // An abstract profile between two others is always used as an input.
  GoldenCase('srgb-v4>abstract>srgb-v4.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v4-abstract-lab.icc'), 0, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
  // A v2 abstract lut16, alone and between two profiles.
  GoldenCase('v2-abstract.lab', [
    GoldenStep(_golden('v2-abstract-lab-lut16.icc'), 0, isInput: true),
  ], 'Lab '),
  GoldenCase('srgb-v4>v2-abstract>srgb-v4.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v2-abstract-lab-lut16.icc'), 0, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
  // Colour space profiles whose device data are Lab or XYZ, used from the
  // PCS through a chain (alone, iccDEV uses them from their device side).
  for (final intent in [0, 1]) ...[
    _chain(['srgb-v4', 'v2-lab-space'], intent),
    _chain(['srgb-v4', 'v2-xyz-space'], intent),
    _chain(['v2-xyz-space', 'srgb-v4'], intent),
  ],
  GoldenCase('abstract.lab', [
    GoldenStep(_golden('v4-abstract-lab.icc'), 0, isInput: true),
  ], 'Lab '),
  // An abstract profile with XYZ values takes and gives PCS XYZ: alone,
  // first and last in a chain.
  GoldenCase('v2-abstract.xyz', [
    GoldenStep(_golden('v2-abstract-xyz-lut16.icc'), 0, isInput: true),
  ], 'XYZ '),
  GoldenCase('v2-abstract-xyz>srgb-v4.relative', [
    GoldenStep(_golden('v2-abstract-xyz-lut16.icc'), 0, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'XYZ '),
  GoldenCase('srgb-v4>v2-abstract-xyz.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v2-abstract-xyz-lut16.icc'), 0, isInput: true),
  ], 'RGB '),

  // Device links: alone, and after an output profile.
  GoldenCase('link-cmyk-cmyk', [
    GoldenStep(_golden('v4-link-cmyk-cmyk.icc'), 0, isInput: true),
  ], 'CMYK'),
  GoldenCase('link-rgb-cmyk', [
    GoldenStep(_golden('v4-link-rgb-cmyk.icc'), 0, isInput: true),
  ], 'RGB '),
  // Links to XYZ and Lab give their values as PCS values.
  GoldenCase('link-rgb-xyz', [
    GoldenStep(_golden('v2-link-rgb-xyz-lut16.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('link-rgb-lab', [
    GoldenStep(_golden('v2-link-rgb-lab-lut16.icc'), 0, isInput: true),
  ], 'RGB '),
  // So an abstract profile can follow them, in either PCS encoding.
  GoldenCase('link-rgb-lab>abstract', [
    GoldenStep(_golden('v2-link-rgb-lab-lut16.icc'), 0, isInput: true),
    GoldenStep(_golden('v4-abstract-lab.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('link-rgb-lab>v2-abstract', [
    GoldenStep(_golden('v2-link-rgb-lab-lut16.icc'), 0, isInput: true),
    GoldenStep(_golden('v2-abstract-lab-lut16.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('link-rgb-xyz>v2-abstract-xyz', [
    GoldenStep(_golden('v2-link-rgb-xyz-lut16.icc'), 0, isInput: true),
    GoldenStep(_golden('v2-abstract-xyz-lut16.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('link-rgb-xyz>abstract>srgb-v4.relative', [
    GoldenStep(_golden('v2-link-rgb-xyz-lut16.icc'), 0, isInput: true),
    GoldenStep(_golden('v4-abstract-lab.icc'), 0, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
  // The profile after a link takes the device values the link gives.
  GoldenCase('link-rgb-cmyk>japancolor>srgb-v4.relative', [
    GoldenStep(_golden('v4-link-rgb-cmyk.icc'), 0, isInput: true),
    const GoldenStep(_japan, 1, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
  GoldenCase('link-rgb-cmyk>link-cmyk-cmyk', [
    GoldenStep(_golden('v4-link-rgb-cmyk.icc'), 0, isInput: true),
    GoldenStep(_golden('v4-link-cmyk-cmyk.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('srgb-v4>japancolor>link-cmyk-cmyk.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    const GoldenStep(_japan, 1, isInput: false),
    GoldenStep(_golden('v4-link-cmyk-cmyk.icc'), 0, isInput: true),
  ], 'RGB '),
  GoldenCase('v2-rgb-matrix-trc>srgb-v4>link-rgb-cmyk.relative', [
    GoldenStep(_iccdev('v2RgbMatrixTRC.icc'), 1, isInput: true),
    const GoldenStep(_srgb, 1, isInput: false),
    GoldenStep(_golden('v4-link-rgb-cmyk.icc'), 0, isInput: true),
  ], 'RGB '),

  // Gamut and preview.
  const GoldenCase('japancolor.gamut', [
    GoldenStep(_japan, 30, isInput: true),
  ], 'Lab '),
  GoldenCase('srgb-v4>v4-cmyk-mab.gamut', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v4-cmyk-mab.icc'), 30, isInput: true),
  ], 'RGB '),
  // Absolute colorimetric preview and gamut: the paper white of the
  // printer profile is not D50, so the PCS is scaled before and after.
  GoldenCase('srgb-v4>v4-cmyk-mab.preview-absolute>srgb-v4.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v4-cmyk-mab.icc'), 23, isInput: false),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
  GoldenCase('v4-cmyk-mab.preview-absolute', [
    GoldenStep(_golden('v4-cmyk-mab.icc'), 23, isInput: false),
  ], 'Lab '),
  GoldenCase('v4-cmyk-mab.preview-relative', [
    GoldenStep(_golden('v4-cmyk-mab.icc'), 21, isInput: false),
  ], 'Lab '),
  const GoldenCase('japancolor.gamut-absolute', [
    GoldenStep(_japan, 33, isInput: true),
  ], 'Lab '),
  GoldenCase('srgb-v4>v4-cmyk-mab.gamut-absolute', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v4-cmyk-mab.icc'), 33, isInput: true),
  ], 'RGB '),
  GoldenCase('srgb-v4>v4-cmyk-mab.preview>srgb-v4.relative', [
    const GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_golden('v4-cmyk-mab.icc'), 21, isInput: false),
    const GoldenStep(_srgb, 1, isInput: false),
  ], 'RGB '),
];

List<List<double>> _grid(int dimensions, List<double> steps) {
  final result = <List<double>>[];
  void walk(List<double> prefix) {
    if (prefix.length == dimensions) {
      result.add(prefix);
      return;
    }
    for (final s in steps) {
      walk([...prefix, s]);
    }
  }

  walk([]);
  return result;
}

List<double> _lab(double l, double a, double b) => [
  l / 100,
  (a + 128) / 255,
  (b + 128) / 255,
];

/// The input values for each colour space, in the encoding of the Dart API
/// (device values 0..1, v4 Lab 0..1, plain XYZ).
final Map<String, List<List<double>>> goldenInputs = {
  'RGB ': [
    ..._grid(3, [0, 0.3, 0.6, 1]),
    [0.1, 0.2, 0.3],
    [0.9, 0.05, 0.6],
    [0.02, 0.98, 0.5],
    [0.5, 0.5, 0.5],
  ],
  'CMYK': [
    ..._grid(4, [0, 0.5, 1]),
    [0.1, 0.2, 0.3, 0.4],
    [0.8, 0.1, 0.6, 0.05],
    [0.33, 0.66, 0.11, 0.9],
    [0.05, 0.05, 0.05, 0.05],
  ],
  'GRAY': [
    for (var i = 0; i <= 20; ++i) [i / 20],
  ],
  '6CLR': [
    ..._grid(6, [0, 1]),
    [0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
    [0.1, 0.3, 0.5, 0.2, 0.7, 0.05],
    [0.6, 0.05, 0.2, 0.1, 0.0, 0.8],
  ],
  'Lab ': [
    for (final l in [0.0, 10.0, 30.0, 50.0, 70.0, 90.0, 100.0])
      for (final (a, b) in [
        (0.0, 0.0),
        (60.0, 0.0),
        (-60.0, 0.0),
        (0.0, 60.0),
        (0.0, -60.0),
        (40.0, -40.0),
        (-30.0, 70.0),
      ])
        _lab(l, a, b),
  ],
  'XYZ ': [
    for (final s in [0.01, 0.1, 0.25, 0.5, 0.75, 1.0])
      [0.9642 * s, 1.0 * s, 0.8249 * s],
    for (final s in [1.0, 0.5])
      for (final rgb in [
        [1.0, 0.0, 0.0],
        [0.0, 1.0, 0.0],
        [0.0, 0.0, 1.0],
        [0.0, 1.0, 1.0],
        [1.0, 0.0, 1.0],
        [1.0, 1.0, 0.0],
      ])
        [
          // XYZ of linear sRGB primaries and secondaries, adapted to D50.
          for (var i = 0; i < 3; ++i)
            s * (_red[i] * rgb[0] + _green[i] * rgb[1] + _blue[i] * rgb[2]),
        ],
  ],
};

const _red = [0.4361, 0.2225, 0.0139];
const _green = [0.3851, 0.7169, 0.0971];
const _blue = [0.1431, 0.0606, 0.7141];

const _named = 'test/resources/iccdev/cmm-namedcolor-v4.icc';
const _matrixTrc = 'test/resources/iccdev/v2RgbMatrixTRC.icc';

/// Golden cases with a named colour profile, whose inputs or outputs are
/// colour names. Written to expected_named.json.
const List<GoldenCase> goldenNamedCases = [
  GoldenCase('named>pcs', [GoldenStep(_named, 1, isInput: true)], 'nmcl'),
  GoldenCase('named>srgb-v4.relative', [
    GoldenStep(_named, 1, isInput: true),
    GoldenStep(_srgb, 1, isInput: false),
  ], 'nmcl'),
  GoldenCase('pcs>named', [GoldenStep(_named, 1, isInput: false)], 'Lab '),
  GoldenCase('srgb-v4>named.relative', [
    GoldenStep(_srgb, 1, isInput: true),
    GoldenStep(_named, 1, isInput: false),
  ], 'RGB '),
  // To a profile with an XYZ PCS: the named colours have a Lab PCS. The
  // other way, from an XYZ PCS to the nearest name, iccDEV refuses.
  GoldenCase('named>v2-rgb-matrix-trc.relative', [
    GoldenStep(_named, 1, isInput: true),
    GoldenStep(_matrixTrc, 1, isInput: false),
  ], 'nmcl'),
];

/// The colour names of test/resources/iccdev/cmm-namedcolor-v4.icc.
const goldenNames = [
  'Violet-Red', 'Red', 'Red-Orange', 'Orange', 'Yellow-Orange', 'Yellow', //
  'Yellow-Green', 'Green', 'Aquamarine', 'Blue', 'Indigo', 'Magenta',
  'Turquoise', 'Goldenrod', 'Spring Green', 'Caribbean Green',
  'Ocean Deep Blue', 'Cerulean', 'Fuchsia', 'Violet',
];
