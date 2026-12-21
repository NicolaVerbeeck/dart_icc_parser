import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';

/// Converts a few CMYK colours through a chain of profiles and back, for
/// example a CMYK profile followed by an RGB profile.
void main(List<String> args) {
  if (args.length < 2) {
    print('Usage: dart icc_parser_example.dart <cmyk_icc_file> <icc_file> ...');
    exit(64);
  }
  final profiles = [for (final path in args) _load(path)];
  final cmm = ColorProfileCmm();

  // The first profile converts CMYK to the PCS, the next one from the PCS,
  // and so on.
  final forward = cmm.buildTransformationsFromProfiles(
    profiles,
    intent: ColorProfileRenderingIntent.icRelativeColorimetric,
    useD2BTags: true,
  );
  // Back through the same profiles in reverse order. With an odd number of
  // profiles the forward chain ends in the PCS, so the way back starts from
  // it. (This counting holds for chains without abstract profiles and device
  // links, which do not alternate direction.)
  final backward = cmm.buildTransformationsFromProfiles(
    profiles.reversed.toList(),
    intent: ColorProfileRenderingIntent.icRelativeColorimetric,
    useD2BTags: true,
    sourceIsPcs: profiles.length.isOdd,
  );

  for (final cmyk in [
    [0.16, 0.32, 1.0, 0.61],
    [0.2, 0.63, 0.45, 0.06],
    [0.0, 0.0, 0.0, 1.0],
  ]) {
    final converted = cmm.apply(forward, Float64List.fromList(cmyk));
    final back = cmm.apply(backward, converted);
    print('$cmyk -> ${_eightBit(converted)} -> ${_rounded(back)}');
  }
}

ColorProfile _load(String path) {
  final bytes = File(path).readAsBytesSync();
  return ColorProfile.fromBytes(
    DataStream(
      data: ByteData.sublistView(bytes),
      length: bytes.length,
      offset: 0,
    ),
  );
}

List<int> _eightBit(List<double> color) =>
    color.map((e) => (e * 255).round().clamp(0, 255)).toList();

List<double> _rounded(List<double> color) =>
    color.map((e) => (e * 1000).round() / 1000).toList();
