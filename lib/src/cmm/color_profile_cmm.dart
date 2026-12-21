import 'dart:typed_data';

import 'package:icc_parser/src/cmm/color_profile_pcs_encoding.dart';
import 'package:icc_parser/src/cmm/color_profile_pcs_transform.dart';
import 'package:icc_parser/src/cmm/color_profile_transform.dart';
import 'package:icc_parser/src/cmm/enums.dart';
import 'package:icc_parser/src/cmm/errors.dart';
import 'package:icc_parser/src/color_profile.dart';
import 'package:icc_parser/src/types/color_profile_enums.dart';
import 'package:icc_parser/src/types/color_profile_header.dart';
import 'package:icc_parser/src/utils/list_utils.dart';
import 'package:meta/meta.dart';

/// Simple color management system based on ICC profiles.
class ColorProfileCmm {
  /// Apply the given transformations to the given pixel. The pixel should have
  /// at least the number of components as the first transformation's source
  ///
  /// Create [steps] by using [buildTransformations] method.
  Float64List apply(
    List<ColorProfileTransformationStep> steps,
    Float64List source,
  ) {
    if (steps.isEmpty) {
      throw ArgumentError.value(steps, 'steps', 'Needs at least one step');
    }
    final needed = steps.first.transform.getSourceColorSpace().numSamples;
    if (source.length < needed) {
      throw ArgumentError.value(
        source,
        'source',
        'Needs $needed values for ${steps.first.transform.getSourceColorSpace()}'
            ', got ${source.length}',
      );
    }
    var pixel = source.copy();
    for (final step in steps) {
      pixel = step.transform.apply(pixel, step);
    }
    return pixel;
  }

  /// Build a list of transformation steps from the given list of transforms.
  ///
  /// Where two transforms meet in the PCS, a step converts between their
  /// PCS encodings (Lab and XYZ, v2 and v4 Lab). Where they meet in a device
  /// space, the spaces must be the same. PCS values going into the first
  /// transform and coming out of the last one use the encoding of the API:
  /// v4 Lab (L/100, (a+128)/255, (b+128)/255) and plain XYZ (D50 white at
  /// Y = 1). That includes the input of an abstract profile and the Lab or
  /// XYZ output of a device link. Values on a device side, such as the Lab
  /// or XYZ data of a colour space profile, keep the encoding of the
  /// profile, as in iccDEV. So does the Lab input of an abstract profile
  /// with a lut16 tag, which iccDEV reads in the v2 encoding of the tag.
  ///
  /// Throws a [BadSpaceLinkException] when two transforms do not connect.
  /// See [buildTransformationsFromProfiles] to have the direction of each
  /// profile worked out.
  List<ColorProfileTransformationStep> buildTransformations(
    List<ColorProfileTransform> transformations,
  ) {
    if (transformations.isEmpty) {
      throw ArgumentError.value(
        transformations,
        'transformations',
        'Needs at least one transform',
      );
    }

    final holders = transformations
        .map((e) => _TransformationStepHolder(transform: e))
        .toList();

    final outputHolders = <_TransformationStepHolder>[];
    final before = ColorProfilePcsEncodingTransform.before(
      transformations.first,
    );
    if (before != null) {
      outputHolders.add(_TransformationStepHolder(transform: before));
    }
    outputHolders.add(holders.first);

    for (var i = 1; i < transformations.length; ++i) {
      final last = holders[i - 1];
      final next = holders[i];

      final lastPcs = last.transform.pcsAtDestination;
      final nextPcs = next.transform.pcsAtSource;
      if (lastPcs && nextPcs) {
        last.useDestinationPCSConversion = false;
        next.useSourcePCSConversion = false;

        final pcsTransform = ColorProfilePCSTransform.connect(
          last.transform,
          next.transform,
        );
        if (pcsTransform != null) {
          outputHolders.add(_TransformationStepHolder(transform: pcsTransform));
        }
      } else if (lastPcs != nextPcs ||
          last.transform.getDestinationColorSpace() !=
              next.transform.getSourceColorSpace()) {
        // PCS values into a device space, or two different device spaces.
        throw const BadSpaceLinkException();
      }
      outputHolders.add(next);
    }

    final after = ColorProfilePcsEncodingTransform.after(transformations.last);
    if (after != null) {
      outputHolders.add(_TransformationStepHolder(transform: after));
    }

    return outputHolders
        .map(
          (e) => ColorProfileTransformationStep(
            transform: e.transform,
            useDestinationPCSConversion: e.useDestinationPCSConversion,
            useSourcePCSConversion: e.useSourcePCSConversion,
          ),
        )
        .toList();
  }

  /// Builds the steps that convert colours through [profiles] in order,
  /// working out the direction of each profile the way iccDEV's CMM does:
  ///
  /// - the first profile converts from its colour space to the PCS, or from
  ///   the PCS when [sourceIsPcs] is set;
  /// - each next profile goes the other way from the one before it, so an
  ///   input profile is followed by an output profile;
  /// - an abstract profile always converts PCS to PCS, in perceptual intent;
  /// - a device link converts device values to device values, and can only
  ///   come first or after a profile used from the PCS; the profile after it
  ///   takes the device values the link gives, as in iccDEV's
  ///   CIccNamedColorCmm. Lab or XYZ values of a link are PCS values, which
  ///   an abstract profile after it takes.
  ///
  /// [intent] applies to every profile, unless [intents] gives one per
  /// profile. [blackPointCompensation] applies black point compensation to
  /// every profile it can apply to: not with absolute colorimetric intent,
  /// nor to device links and abstract profiles.
  List<ColorProfileTransformationStep> buildTransformationsFromProfiles(
    List<ColorProfile> profiles, {
    ColorProfileRenderingIntent intent = ColorProfileRenderingIntent.perceptual,
    List<ColorProfileRenderingIntent>? intents,
    ColorProfileInterpolation interpolation =
        ColorProfileInterpolation.tetrahedral,
    bool useD2BTags = false,
    bool sourceIsPcs = false,
    bool blackPointCompensation = false,
  }) {
    if (intents != null && intents.length != profiles.length) {
      throw ArgumentError.value(
        intents,
        'intents',
        'Needs one intent per profile (${profiles.length})',
      );
    }
    var lastInput = sourceIsPcs;
    final transforms = <ColorProfileTransform>[];
    for (var i = 0; i < profiles.length; ++i) {
      final profile = profiles[i];
      var isInput = !lastInput;
      if (profile.header.resolvedDeviceClass == DeviceClass.abstract) {
        isInput = true;
      }
      final profileIntent = intents?[i] ?? intent;
      final deviceClass = profile.header.resolvedDeviceClass;
      transforms.add(
        ColorProfileTransform.create(
          profile: profile,
          isInput: isInput,
          intent: profileIntent,
          interpolation: interpolation,
          lutType: ColorProfileTransformLutType.color,
          useD2BTags: useD2BTags,
          blackPointCompensation:
              blackPointCompensation &&
              profileIntent !=
                  ColorProfileRenderingIntent.icAbsoluteColorimetric &&
              deviceClass != DeviceClass.link &&
              deviceClass != DeviceClass.abstract,
        ),
      );
      // A device link gives device values: the next profile takes them.
      lastInput =
          isInput && profile.header.resolvedDeviceClass != DeviceClass.link;
    }
    return buildTransformations(transforms);
  }
}

class _TransformationStepHolder {
  final ColorProfileTransform transform;
  bool useDestinationPCSConversion = true;
  bool useSourcePCSConversion = true;

  _TransformationStepHolder({required this.transform});
}

/// A single step in the color profile transformation.
@immutable
class ColorProfileTransformationStep {
  /// The transformation to apply.
  final ColorProfileTransform transform;

  /// Whether to convert the destination to the PCS color space.
  final bool useDestinationPCSConversion;

  /// Whether to convert the source to the PCS color space.
  final bool useSourcePCSConversion;

  /// Creates a new transformation step.
  const ColorProfileTransformationStep({
    required this.transform,
    required this.useDestinationPCSConversion,
    required this.useSourcePCSConversion,
  });
}
