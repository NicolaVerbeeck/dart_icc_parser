// A malformed profile must fail with an Exception, never an Error such as a
// RangeError, and never hang or allocate without bound.

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:icc_parser/icc_cmm.dart';
import 'package:test/test.dart';

/// Parses [bytes], reads every tag, checks the profile ID, writes the
/// profile back, and builds and applies a transform in each direction and
/// intent. Exceptions are expected for broken profiles;
/// anything else escapes and fails the test.
void _exercise(Uint8List bytes) {
  final ColorProfile profile;
  try {
    profile = ColorProfile.fromBytes(
      DataStream(
        data: ByteData.sublistView(bytes),
        length: bytes.length,
        offset: 0,
      ),
    );
  } on Exception {
    return;
  }
  profile.toString();
  for (final entry in profile.tagTable.tags) {
    try {
      entry.read(profile.stream);
    } on Exception {
      // A broken tag.
    }
  }
  try {
    profile.hasValidProfileId;
    profile.write();
  } on Exception {
    // A header or a tag table that cannot be written back.
  }
  for (final isInput in [true, false]) {
    for (final intent in ColorProfileRenderingIntent.values) {
      try {
        final cmm = ColorProfileCmm();
        final transform = ColorProfileTransform.create(
          profile: profile,
          isInput: isInput,
          intent: intent,
          interpolation: ColorProfileInterpolation.tetrahedral,
          lutType: ColorProfileTransformLutType.color,
          useD2BTags: true,
        );
        final steps = cmm.buildTransformations([transform]);
        // A transform that takes PCS values gets three, as a caller gives
        // them; any other gets more than any colour space has.
        final values = transform.pcsAtSource ? 3 : 16;
        cmm.apply(steps, Float64List(values)..fillRange(0, values, 0.5));
      } on Exception {
        // Not usable in this direction or intent.
      }
    }
  }
}

void main() {
  group('Malformed profiles from iccDEV', () {
    final files =
        Directory('test/resources/iccdev/malformed')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.icc'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    for (final file in files) {
      test(file.uri.pathSegments.last, () {
        _exercise(file.readAsBytesSync());
      });
    }
  });

  const sources = [
    'test/resources/sRGB_v4_ICC_preference.icc',
    'test/resources/iccdev/v2CmykLut16.icc',
    'test/resources/iccdev/v2RgbMatrixTRC.icc',
    'test/resources/iccdev/para-gamma-2.4.icc',
    'test/resources/golden/v4-cmyk-mab.icc',
    'test/resources/golden/v2-rgb-lut16-xyz.icc',
  ];

  group('Profiles of another class', () {
    // A profile whose class does not fit its colour spaces, such as a CMYK
    // profile marked abstract (bytes 12 to 15 of the header).
    const classes = ['scnr', 'mntr', 'prtr', 'link', 'abst', 'spac', 'nmcl'];
    for (final source in sources) {
      test(source.split('/').last, () {
        final original = File(source).readAsBytesSync();
        for (final deviceClass in classes) {
          _exercise(
            Uint8List.fromList(original)
              ..setRange(12, 16, deviceClass.codeUnits),
          );
        }
      });
    }
  });

  group('Mutated profiles', () {
    for (final source in sources) {
      test(source.split('/').last, () {
        final original = File(source).readAsBytesSync();
        final random = Random(source.length);
        for (var i = 0; i < 150; ++i) {
          final bytes = Uint8List.fromList(original);
          if (i % 5 == 0) {
            // Truncate.
            _exercise(
              Uint8List.sublistView(bytes, 0, random.nextInt(bytes.length)),
            );
            continue;
          }
          // Corrupt a few bytes, mostly in the header, the tag table and the
          // first bytes of tags, where the counts and offsets are.
          final tableEnd = min(bytes.length, 132 + 12 * 32);
          for (var n = 1 + random.nextInt(4); n > 0; --n) {
            final at = random.nextBool()
                ? random.nextInt(tableEnd)
                : random.nextInt(bytes.length);
            bytes[at] = random.nextBool()
                ? random.nextInt(256)
                : bytes[at] ^ (1 << random.nextInt(8));
          }
          _exercise(bytes);
        }
      });
    }
  });
}
