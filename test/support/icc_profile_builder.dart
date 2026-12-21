// Test support: builds ICC profiles byte by byte, so tests and the golden
// generator can create profiles with exactly the tags they need.
//
// Everything here follows ICC.1:2022 (v4.4); the v2 types (mft1, mft2,
// textDescriptionType) follow ICC.1:2001-04.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// The D50 illuminant as profiles usually encode it (s15Fixed16).
const d50 = [63190 / 65536, 1.0, 54061 / 65536];

/// Returns the big-endian integer value of a four character signature.
int sig(String signature) {
  assert(signature.length == 4, 'A signature has 4 characters: $signature');
  return signature.codeUnits.fold(0, (value, c) => (value << 8) | c);
}

/// A growable big-endian byte writer.
class ByteWriter {
  final _bytes = BytesBuilder(copy: false);

  /// Number of bytes written so far.
  int get length => _bytes.length;

  /// Writes an unsigned 8 bit value.
  void u8(int value) => _bytes.addByte(value & 0xFF);

  /// Writes an unsigned 16 bit value.
  void u16(int value) =>
      bytes((ByteData(2)..setUint16(0, value & 0xFFFF)).buffer.asUint8List());

  /// Writes an unsigned 32 bit value.
  void u32(int value) => bytes(
    (ByteData(4)..setUint32(0, value & 0xFFFFFFFF)).buffer.asUint8List(),
  );

  /// Writes a signed 32 bit value.
  void s32(int value) =>
      bytes((ByteData(4)..setInt32(0, value)).buffer.asUint8List());

  /// Writes an s15Fixed16Number.
  void s15f16(double value) => s32((value * 65536).round());

  /// Writes a u16Fixed16Number.
  void u16f16(double value) => u32((value * 65536).round());

  /// Writes a four character signature.
  void signature(String value) => u32(sig(value));

  /// Writes raw bytes.
  void bytes(List<int> value) => _bytes.add(value);

  /// Writes [count] zero bytes.
  void zeros(int count) => _bytes.add(Uint8List(count));

  /// Pads with zeros until the length is a multiple of 4.
  void pad4() => zeros((4 - length % 4) % 4);

  /// Returns the bytes written.
  Uint8List takeBytes() => _bytes.takeBytes();
}

/// Builds a profile: a header, a tag table and the tag data.
class IccProfileBuilder {
  /// Profile version, e.g. `0x04300000` for 4.3 or `0x02400000` for 2.4.
  final int version;

  /// Profile class signature, e.g. `mntr`, `prtr`, `scnr`, `link`, `abst`.
  final String deviceClass;

  /// Data colour space signature, e.g. `RGB `, `CMYK`, `GRAY`.
  final String colorSpace;

  /// PCS signature: `XYZ ` or `Lab ` (or a device space for links).
  final String pcs;

  /// Header rendering intent.
  final int renderingIntent;

  /// Header flags.
  final int flags;

  /// The PCS illuminant.
  final List<double> illuminant;

  final _tags = <(String, Object)>[];

  /// Creates a builder for a profile with the given header fields.
  IccProfileBuilder({
    required this.deviceClass,
    required this.colorSpace,
    required this.pcs,
    this.version = 0x04300000,
    this.renderingIntent = 0,
    this.flags = 0,
    this.illuminant = d50,
  });

  /// Adds a tag with its own data.
  void add(String signature, Uint8List data) => _tags.add((signature, data));

  /// Adds a tag that shares the data of the earlier tag [sameAs].
  void share(String signature, String sameAs) => _tags.add((signature, sameAs));

  /// Writes the profile. Tag data is 4-byte aligned; shared tags point at the
  /// data of the tag they share. The profile ID is left zero.
  Uint8List build() {
    final tableSize = 4 + _tags.length * 12;
    final data = ByteWriter();
    final placed = <String, (int, int)>{};
    final entries = <(String, int, int)>[];
    for (final (signature, content) in _tags) {
      if (content is String) {
        final target = placed[content];
        if (target == null) {
          throw ArgumentError('$signature shares $content, add it first');
        }
        entries.add((signature, target.$1, target.$2));
        placed[signature] = target;
      } else {
        data.pad4();
        final offset = 128 + tableSize + data.length;
        final bytes = content as Uint8List;
        data.bytes(bytes);
        entries.add((signature, offset, bytes.length));
        placed[signature] = (offset, bytes.length);
      }
    }
    data.pad4();
    final tagData = data.takeBytes();
    final size = 128 + tableSize + tagData.length;

    final out = ByteWriter()
      ..u32(size)
      ..u32(0) // CMM
      ..u32(version)
      ..signature(deviceClass)
      ..signature(colorSpace)
      ..signature(pcs)
      ..u16(2026)
      ..u16(1)
      ..u16(1)
      ..u16(0)
      ..u16(0)
      ..u16(0)
      ..signature('acsp')
      ..u32(0) // platform
      ..u32(flags)
      ..u32(0) // manufacturer
      ..u32(0) // model
      ..zeros(8) // attributes
      ..u32(renderingIntent)
      ..s15f16(illuminant[0])
      ..s15f16(illuminant[1])
      ..s15f16(illuminant[2])
      ..u32(0) // creator
      ..zeros(16) // profile ID
      ..zeros(28) // reserved
      ..u32(entries.length);
    for (final (signature, offset, length) in entries) {
      out
        ..signature(signature)
        ..u32(offset)
        ..u32(length);
    }
    out.bytes(tagData);
    return out.takeBytes();
  }
}

/// Encodes an XYZType with one or more XYZ values.
Uint8List xyzType(List<List<double>> values) {
  final w = ByteWriter()
    ..signature('XYZ ')
    ..u32(0);
  for (final xyz in values) {
    for (final v in xyz) {
      w.s15f16(v);
    }
  }
  return w.takeBytes();
}

/// Encodes an s15Fixed16ArrayType.
Uint8List sf32Type(List<double> values) {
  final w = ByteWriter()
    ..signature('sf32')
    ..u32(0);
  values.forEach(w.s15f16);
  return w.takeBytes();
}

/// Encodes a curveType with sampled [entries] in 0..1.
Uint8List curvType(List<double> entries) {
  final w = ByteWriter()
    ..signature('curv')
    ..u32(0)
    ..u32(entries.length);
  for (final e in entries) {
    w.u16((e.clamp(0.0, 1.0) * 65535).round());
  }
  return w.takeBytes();
}

/// Encodes a curveType with a single gamma value (u8Fixed8Number).
Uint8List curvGammaType(double gamma) {
  return (ByteWriter()
        ..signature('curv')
        ..u32(0)
        ..u32(1)
        ..u16((gamma * 256).round()))
      .takeBytes();
}

/// Encodes an identity curveType (no entries).
Uint8List curvIdentityType() {
  return (ByteWriter()
        ..signature('curv')
        ..u32(0)
        ..u32(0))
      .takeBytes();
}

/// Encodes a curveType of [count] entries sampled from [f] on 0..1.
Uint8List curvSampled(int count, double Function(double) f) =>
    curvType([for (var i = 0; i < count; ++i) f(i / (count - 1))]);

/// Encodes a parametricCurveType of [functionType] (0 to 4).
Uint8List paraType(int functionType, List<double> params) {
  const counts = [1, 3, 4, 5, 7];
  if (params.length != counts[functionType]) {
    throw ArgumentError(
      'Function type $functionType takes '
      '${counts[functionType]} parameters',
    );
  }
  final w = ByteWriter()
    ..signature('para')
    ..u32(0)
    ..u16(functionType)
    ..u16(0);
  params.forEach(w.s15f16);
  return w.takeBytes();
}

/// The sRGB tone curve as a parametric curve of type 3.
Uint8List srgbParaType() =>
    paraType(3, [2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045]);

/// A multi-dimensional colour lookup table with values in 0..1.
class Clut {
  /// Number of grid points of each input channel.
  final List<int> gridPoints;

  /// Number of output channels.
  final int outputChannels;

  /// Output values in ICC order: the first input channel varies slowest.
  final List<double> values;

  /// Creates a CLUT from its values.
  Clut(this.gridPoints, this.outputChannels, this.values) {
    final expected = gridPoints.fold(1, (a, b) => a * b) * outputChannels;
    if (values.length != expected) {
      throw ArgumentError('Expected $expected values, got ${values.length}');
    }
  }

  /// Samples [f] at every grid point. [f] receives the input values in 0..1
  /// and returns [outputChannels] values in 0..1.
  factory Clut.sample(
    List<int> gridPoints,
    int outputChannels,
    List<double> Function(List<double> input) f,
  ) {
    final values = <double>[];
    final index = List.filled(gridPoints.length, 0);
    final total = gridPoints.fold(1, (a, b) => a * b);
    for (var n = 0; n < total; ++n) {
      var rest = n;
      for (var i = gridPoints.length - 1; i >= 0; --i) {
        index[i] = rest % gridPoints[i];
        rest ~/= gridPoints[i];
      }
      final input = [
        for (var i = 0; i < gridPoints.length; ++i)
          index[i] / (gridPoints[i] - 1),
      ];
      final output = f(input);
      if (output.length != outputChannels) {
        throw ArgumentError('f returned ${output.length} values');
      }
      values.addAll(output);
    }
    return Clut(gridPoints, outputChannels, values);
  }

  /// Number of input channels.
  int get inputChannels => gridPoints.length;
}

void _writeTable(ByteWriter w, List<double> values, {required int bytes}) {
  for (final v in values) {
    final c = v.clamp(0.0, 1.0);
    if (bytes == 1) {
      w.u8((c * 255).round());
    } else {
      w.u16((c * 65535).round());
    }
  }
}

const _identity3x3 = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0];

List<double> _identityTable(int entries) => [
  for (var i = 0; i < entries; ++i) i / (entries - 1),
];

/// Encodes a lut8Type (mft1). Tables default to identity, the matrix to the
/// identity matrix. [clut] must have the same number of grid points in each
/// dimension.
Uint8List lut8Type({
  required Clut clut,
  List<double> matrix = _identity3x3,
  List<List<double>>? inputTables,
  List<List<double>>? outputTables,
}) => _lutType(
  'mft1',
  clut: clut,
  matrix: matrix,
  inputTables: inputTables,
  outputTables: outputTables,
  inputEntries: 256,
  outputEntries: 256,
  bytes: 1,
);

/// Encodes a lut16Type (mft2). Tables default to identity tables of
/// [inputEntries] and [outputEntries] entries, the matrix to identity.
Uint8List lut16Type({
  required Clut clut,
  List<double> matrix = _identity3x3,
  List<List<double>>? inputTables,
  List<List<double>>? outputTables,
  int inputEntries = 256,
  int outputEntries = 256,
}) => _lutType(
  'mft2',
  clut: clut,
  matrix: matrix,
  inputTables: inputTables,
  outputTables: outputTables,
  inputEntries: inputTables?.first.length ?? inputEntries,
  outputEntries: outputTables?.first.length ?? outputEntries,
  bytes: 2,
);

Uint8List _lutType(
  String type, {
  required Clut clut,
  required List<double> matrix,
  required List<List<double>>? inputTables,
  required List<List<double>>? outputTables,
  required int inputEntries,
  required int outputEntries,
  required int bytes,
}) {
  final grid = clut.gridPoints.first;
  if (clut.gridPoints.any((g) => g != grid)) {
    throw ArgumentError('$type needs the same grid size in each dimension');
  }
  final w = ByteWriter()
    ..signature(type)
    ..u32(0)
    ..u8(clut.inputChannels)
    ..u8(clut.outputChannels)
    ..u8(grid)
    ..u8(0);
  matrix.forEach(w.s15f16);
  if (bytes == 2) {
    w
      ..u16(inputEntries)
      ..u16(outputEntries);
  }
  for (var i = 0; i < clut.inputChannels; ++i) {
    _writeTable(
      w,
      inputTables?[i] ?? _identityTable(inputEntries),
      bytes: bytes,
    );
  }
  _writeTable(w, clut.values, bytes: bytes);
  for (var i = 0; i < clut.outputChannels; ++i) {
    _writeTable(
      w,
      outputTables?[i] ?? _identityTable(outputEntries),
      bytes: bytes,
    );
  }
  return w.takeBytes();
}

/// Encodes a lutAToBType (mAB). Curves are complete curveType or
/// parametricCurveType encodings. [matrix] has 12 values: the 3x3 matrix in
/// row order followed by the 3 offsets.
Uint8List lutAToBType({
  required int inputChannels,
  required int outputChannels,
  required List<Uint8List> bCurves,
  List<double>? matrix,
  List<Uint8List>? mCurves,
  Clut? clut,
  int clutPrecision = 2,
  List<Uint8List>? aCurves,
}) => _lutABType(
  'mAB ',
  inputChannels,
  outputChannels,
  bCurves: bCurves,
  matrix: matrix,
  mCurves: mCurves,
  clut: clut,
  clutPrecision: clutPrecision,
  aCurves: aCurves,
);

/// Encodes a lutBToAType (mBA). See [lutAToBType]; the B curves are on the
/// input side and the A curves on the output side.
Uint8List lutBToAType({
  required int inputChannels,
  required int outputChannels,
  required List<Uint8List> bCurves,
  List<double>? matrix,
  List<Uint8List>? mCurves,
  Clut? clut,
  int clutPrecision = 2,
  List<Uint8List>? aCurves,
}) => _lutABType(
  'mBA ',
  inputChannels,
  outputChannels,
  bCurves: bCurves,
  matrix: matrix,
  mCurves: mCurves,
  clut: clut,
  clutPrecision: clutPrecision,
  aCurves: aCurves,
);

Uint8List _lutABType(
  String type,
  int inputChannels,
  int outputChannels, {
  required List<Uint8List> bCurves,
  required List<double>? matrix,
  required List<Uint8List>? mCurves,
  required Clut? clut,
  required int clutPrecision,
  required List<Uint8List>? aCurves,
}) {
  final body = ByteWriter();
  int place(void Function(ByteWriter) write) {
    body.pad4();
    final offset = 32 + body.length;
    write(body);
    return offset;
  }

  void curves(ByteWriter w, List<Uint8List> list) {
    for (final c in list) {
      w
        ..bytes(c)
        ..pad4();
    }
  }

  final bOffset = place((w) => curves(w, bCurves));
  final matrixOffset = matrix == null
      ? 0
      : place((w) {
          if (matrix.length != 12) {
            throw ArgumentError('The matrix has 12 values');
          }
          matrix.forEach(w.s15f16);
        });
  final mOffset = mCurves == null ? 0 : place((w) => curves(w, mCurves));
  final clutOffset = clut == null
      ? 0
      : place((w) {
          for (var i = 0; i < 16; ++i) {
            w.u8(i < clut.inputChannels ? clut.gridPoints[i] : 0);
          }
          w
            ..u8(clutPrecision)
            ..zeros(3);
          _writeTable(w, clut.values, bytes: clutPrecision);
        });
  final aOffset = aCurves == null ? 0 : place((w) => curves(w, aCurves));
  body.pad4();

  return (ByteWriter()
        ..signature(type)
        ..u32(0)
        ..u8(inputChannels)
        ..u8(outputChannels)
        ..u16(0)
        ..u32(bOffset)
        ..u32(matrixOffset)
        ..u32(mOffset)
        ..u32(clutOffset)
        ..u32(aOffset)
        ..bytes(body.takeBytes()))
      .takeBytes();
}

/// Encodes a v2 textDescriptionType with an ASCII description.
Uint8List textDescriptionType(String text) {
  final ascii = [...latin1.encode(text), 0];
  return (ByteWriter()
        ..signature('desc')
        ..u32(0)
        ..u32(ascii.length)
        ..bytes(ascii)
        ..u32(0) // Unicode language code
        ..u32(0) // Unicode count
        ..u16(0) // ScriptCode code
        ..u8(0) // ScriptCode count
        ..zeros(67))
      .takeBytes();
}

/// Encodes a textType (v2 copyright).
Uint8List textType(String text) {
  return (ByteWriter()
        ..signature('text')
        ..u32(0)
        ..bytes([...latin1.encode(text), 0]))
      .takeBytes();
}

/// Encodes a multiLocalizedUnicodeType with one en-US record per entry of
/// [records] (language, country, text).
Uint8List mlucType(List<(String, String, String)> records) {
  final strings = [for (final (_, _, text) in records) _utf16be(text)];
  final w = ByteWriter()
    ..signature('mluc')
    ..u32(0)
    ..u32(records.length)
    ..u32(12);
  var offset = 16 + records.length * 12;
  for (var i = 0; i < records.length; ++i) {
    final (language, country, _) = records[i];
    w
      ..u16(language.codeUnitAt(0) << 8 | language.codeUnitAt(1))
      ..u16(country.codeUnitAt(0) << 8 | country.codeUnitAt(1))
      ..u32(strings[i].length)
      ..u32(offset);
    offset += strings[i].length;
  }
  strings.forEach(w.bytes);
  return w.takeBytes();
}

/// Encodes a profileSequenceDescType with one entry per description, each
/// with empty manufacturer and model signatures. Descriptions use [mlucType]
/// for v4 and [textDescriptionType] for v2.
Uint8List pseqType(List<String> descriptions, {required bool v4}) {
  final w = ByteWriter()
    ..signature('pseq')
    ..u32(0)
    ..u32(descriptions.length);
  for (final description in descriptions) {
    final text = v4
        ? mlucType([('en', 'US', description)])
        : textDescriptionType(description);
    w
      ..u32(0) // manufacturer
      ..u32(0) // model
      ..zeros(8) // attributes
      ..u32(0) // technology
      ..bytes(text)
      ..pad4()
      ..bytes(text)
      ..pad4();
  }
  return w.takeBytes();
}

/// Encodes a namedColor2Type (ncl2). Each colour is its root name, its 3
/// PCS values and its device values, all as stored (0 to 65535). Every
/// colour needs the same number of device values.
Uint8List namedColor2Type(
  List<(String, List<int>, List<int>)> colors, {
  String prefix = '',
  String suffix = '',
  int vendorFlags = 0,
  int? deviceCount,
}) {
  final w = ByteWriter()
    ..signature('ncl2')
    ..u32(0)
    ..u32(vendorFlags)
    ..u32(colors.length)
    ..u32(deviceCount ?? (colors.isEmpty ? 0 : colors.first.$3.length));
  void name(String value) {
    final bytes = latin1.encode(value);
    w
      ..bytes(bytes)
      ..zeros(32 - bytes.length);
  }

  name(prefix);
  name(suffix);
  for (final (root, pcs, device) in colors) {
    name(root);
    pcs.forEach(w.u16);
    device.forEach(w.u16);
  }
  return w.takeBytes();
}

Uint8List _utf16be(String text) {
  final w = ByteWriter();
  text.codeUnits.forEach(w.u16);
  return w.takeBytes();
}

/// Converts CIELAB to encoded v4 PCS Lab values in 0..1.
List<double> labToPcs(double l, double a, double b) => [
  l / 100,
  (a + 128) / 255,
  (b + 128) / 255,
];

/// Converts encoded v4 PCS Lab values in 0..1 to CIELAB.
List<double> pcsToLab(List<double> pcs) => [
  pcs[0] * 100,
  pcs[1] * 255 - 128,
  pcs[2] * 255 - 128,
];

/// A smooth curve used to give synthetic profiles non-trivial shapes.
double gammaCurve(double x, double gamma) => math.pow(x, gamma).toDouble();
