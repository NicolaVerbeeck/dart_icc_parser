import 'dart:io';
import 'dart:typed_data';

import 'package:icc_parser/icc_parser.dart';

/// Converts a few CMYK colours with a CMYK profile to the colour space of a
/// second device profile, such as an RGB profile, and back.
void main(List<String> args) {
  if (args.length != 2) {
    print('Usage: dart icc_parser_example.dart <cmyk_icc_file> <icc_file>');
    exit(64);
  }
  final cmyk = _load(args[0]);
  final device = _load(args[1]);
  // Both profiles are used in both directions, which device links,
  // abstract and named colour profiles are not.
  for (final (path, profile) in [(args[0], cmyk), (args[1], device)]) {
    if (const [
      DeviceClass.link,
      DeviceClass.abstract,
      DeviceClass.namedColor,
    ].contains(profile.header.resolvedDeviceClass)) {
      print('$path is not a device profile');
      exit(64);
    }
  }
  if (cmyk.header.resolvedColorSpace != ColorSpaceSignature.icSigCmykData) {
    print('${args[0]} is not a CMYK profile');
    exit(64);
  }
  final cmm = ColorProfileCmm();

  // The CMYK profile converts CMYK to the PCS, the other one from the PCS
  // to its colour space; and the other way round on the way back.
  final forward = cmm.buildTransformationsFromProfiles(
    [cmyk, device],
    intent: ColorProfileRenderingIntent.icRelativeColorimetric,
    useD2BTags: true,
  );
  final backward = cmm.buildTransformationsFromProfiles(
    [device, cmyk],
    intent: ColorProfileRenderingIntent.icRelativeColorimetric,
    useD2BTags: true,
  );

  for (final color in [
    [0.16, 0.32, 1.0, 0.61],
    [0.2, 0.63, 0.45, 0.06],
    [0.0, 0.0, 0.0, 1.0],
  ]) {
    final converted = cmm.apply(forward, Float64List.fromList(color));
    final back = cmm.apply(backward, converted);
    print('$color -> ${_eightBit(converted)} -> ${_rounded(back)}');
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
