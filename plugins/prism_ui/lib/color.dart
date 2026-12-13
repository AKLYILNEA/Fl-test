import 'dart:math';

import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/widgets.dart';
import 'package:prism_ui/hct/dynamic_color.dart';
import 'package:prism_ui/hct/dynamic_scheme.dart';
import 'package:prism_ui/hct/hct.dart';
import 'package:prism_ui/hct/material_dynamic_colors.dart';
import 'package:prism_ui/hct/tonal_palette.dart';
import 'package:prism_ui/theme_data.dart';

enum ColorStyle {
  vivid,
  tinted,
  soft,
  monochrome;

  Variant get _variant => switch (this) {
    vivid || tinted => Variant.content,
    soft => Variant.tonalSpot,
    monochrome => Variant.monochrome,
  };
}

/// `.agents/surfaces.md` explains why each role this replaces leaves
/// Material's value.
ColorScheme seededColorScheme({
  required Color seedColor,
  required Brightness brightness,
  ColorStyle style = ColorStyle.vivid,
}) {
  final dark = brightness == Brightness.dark;
  final source = Hct.fromInt(seedColor.toARGB32());
  final scheme = _dynamicScheme(source, dark, style);
  final primary = scheme.primaryPalette;
  final container = TonalPalette.of(
    primary.hue,
    min(primary.chroma, _primaryContainerChroma),
  );
  final tint = style == ColorStyle.tinted
      ? min(source.chroma / _tintDivisor, _maxTintChroma)
      : null;
  Color neutral(DynamicColor role, double maxChroma, [double? darkTone]) {
    final palette = role.palette(scheme);
    return Color(
      Hct.from(
        palette.hue,
        tint ?? min(palette.chroma, maxChroma),
        (dark ? darkTone : null) ?? role.getTone(scheme),
      ).toInt(),
    );
  }

  Color role(DynamicColor color) => Color(color.getArgb(scheme));

  final paperChroma = dark ? _surfaceChroma : _paperChroma;
  final accent = switch (style) {
    ColorStyle.vivid || ColorStyle.tinted => _accent(seedColor, source, dark),
    ColorStyle.soft || ColorStyle.monochrome => null,
  };
  final primaryColor = accent?.primary ?? role(MaterialDynamicColors.primary);
  return ColorScheme(
    brightness: brightness,
    primary: primaryColor,
    onPrimary: accent?.onPrimary ?? role(MaterialDynamicColors.onPrimary),
    surfaceTint: primaryColor,
    primaryContainer: Color(container.get(dark ? 30 : 90)),
    onPrimaryContainer: Color(container.get(dark ? 90 : 30)),
    primaryFixed: role(MaterialDynamicColors.primaryFixed),
    primaryFixedDim: role(MaterialDynamicColors.primaryFixedDim),
    onPrimaryFixed: role(MaterialDynamicColors.onPrimaryFixed),
    onPrimaryFixedVariant: role(MaterialDynamicColors.onPrimaryFixedVariant),
    secondary: role(MaterialDynamicColors.secondary),
    onSecondary: role(MaterialDynamicColors.onSecondary),
    secondaryContainer: role(MaterialDynamicColors.secondaryContainer),
    onSecondaryContainer: role(MaterialDynamicColors.onSecondaryContainer),
    secondaryFixed: role(MaterialDynamicColors.secondaryFixed),
    secondaryFixedDim: role(MaterialDynamicColors.secondaryFixedDim),
    onSecondaryFixed: role(MaterialDynamicColors.onSecondaryFixed),
    onSecondaryFixedVariant: role(
      MaterialDynamicColors.onSecondaryFixedVariant,
    ),
    tertiary: role(MaterialDynamicColors.tertiary),
    onTertiary: role(MaterialDynamicColors.onTertiary),
    tertiaryContainer: role(MaterialDynamicColors.tertiaryContainer),
    onTertiaryContainer: role(MaterialDynamicColors.onTertiaryContainer),
    tertiaryFixed: role(MaterialDynamicColors.tertiaryFixed),
    tertiaryFixedDim: role(MaterialDynamicColors.tertiaryFixedDim),
    onTertiaryFixed: role(MaterialDynamicColors.onTertiaryFixed),
    onTertiaryFixedVariant: role(MaterialDynamicColors.onTertiaryFixedVariant),
    error: role(MaterialDynamicColors.error),
    onError: role(MaterialDynamicColors.onError),
    errorContainer: role(MaterialDynamicColors.errorContainer),
    onErrorContainer: role(MaterialDynamicColors.onErrorContainer),
    outline: role(MaterialDynamicColors.outline),
    onSurface: dark
        ? Color(
            MaterialDynamicColors.onSurface
                .palette(scheme)
                .get(_darkOnSurfaceTone),
          )
        : role(MaterialDynamicColors.onSurface),
    onSurfaceVariant: role(MaterialDynamicColors.onSurfaceVariant),
    inverseSurface: role(MaterialDynamicColors.inverseSurface),
    onInverseSurface: role(MaterialDynamicColors.inverseOnSurface),
    inversePrimary: role(MaterialDynamicColors.inversePrimary),
    shadow: role(MaterialDynamicColors.shadow),
    scrim: role(MaterialDynamicColors.scrim),
    surface: neutral(MaterialDynamicColors.surface, paperChroma),
    surfaceBright: neutral(MaterialDynamicColors.surfaceBright, paperChroma),
    surfaceDim: neutral(MaterialDynamicColors.surfaceDim, _surfaceChroma),
    surfaceContainerLowest: neutral(
      MaterialDynamicColors.surfaceContainerLowest,
      _surfaceChroma,
    ),
    surfaceContainerLow: neutral(
      MaterialDynamicColors.surfaceContainerLow,
      _surfaceChroma,
    ),
    surfaceContainer: neutral(
      MaterialDynamicColors.surfaceContainer,
      _surfaceChroma,
      _darkCardTone,
    ),
    surfaceContainerHigh: neutral(
      MaterialDynamicColors.surfaceContainerHigh,
      _surfaceChroma,
      _darkBlockTone,
    ),
    surfaceContainerHighest: neutral(
      MaterialDynamicColors.surfaceContainerHighest,
      _surfaceChroma,
      _darkInsetTone,
    ),
    outlineVariant: neutral(MaterialDynamicColors.outlineVariant, 4),
    statusFills: accent == null
        ? StatusFills(
            success: Color(_successPalette.get(dark ? 80 : 40)),
            onSuccess: Color(_successPalette.get(dark ? 20 : 100)),
            warning: Color(_warningPalette.get(dark ? 80 : 40)),
            onWarning: Color(_warningPalette.get(dark ? 20 : 100)),
            error: role(MaterialDynamicColors.error),
            onError: role(MaterialDynamicColors.onError),
          )
        : StatusFills.vivid(brightness),
  );
}

const _surfaceChroma = 3.0;

const _paperChroma = 1.5;

const _tintDivisor = 6.0;

const _maxTintChroma = 10.0;

const _primaryContainerChroma = 48.0;

// Green holds a chroma of about 60 at tone 90, which filled a container with
// a vivid slab; error and warning containers sit near 13 to 16 there.
const _statusContainerChroma = 16.0;

const _darkOnSurfaceTone = 97;

const _darkCardTone = 15.0;

const _darkBlockTone = 21.0;

const _darkInsetTone = 27.0;

const _minAccentTone = 35.0;

const _maxAccentTone = 60.0;

const _darkAccentLift = 3.0;

const _minDarkAccentTone = 50.0;

const _maxDarkAccentTone = 75.0;

typedef _Accent = ({Color primary, Color onPrimary});

_Accent _accent(Color seedColor, Hct seed, bool dark) {
  final tone = dark
      ? clampDouble(
          seed.tone + _darkAccentLift,
          _minDarkAccentTone,
          _maxDarkAccentTone,
        )
      : clampDouble(seed.tone, _minAccentTone, _maxAccentTone);
  return (
    primary: tone == seed.tone
        ? seedColor
        : Color(Hct.from(seed.hue, seed.chroma, tone).toInt()),
    onPrimary: tone <= _maxAccentTone
        ? Colors.white
        : Color(TonalPalette.of(seed.hue, seed.chroma).get(10)),
  );
}

DynamicScheme? _lastScheme;

// Palettes do not depend on brightness, and a seed's light and dark schemes
// are built one after the other, so the second takes the first one's rather
// than running the content variant's temperature analysis again.
DynamicScheme _dynamicScheme(Hct source, bool dark, ColorStyle style) {
  final last = _lastScheme;
  final scheme =
      last != null &&
          last.sourceColorArgb == source.toInt() &&
          last.variant == style._variant
      ? DynamicScheme(
          sourceColorHct: source,
          variant: last.variant,
          isDark: dark,
          primaryPalette: last.primaryPalette,
          secondaryPalette: last.secondaryPalette,
          tertiaryPalette: last.tertiaryPalette,
          neutralPalette: last.neutralPalette,
          neutralVariantPalette: last.neutralVariantPalette,
        )
      : switch (style) {
          ColorStyle.vivid || ColorStyle.tinted => DynamicScheme.content(
            sourceColorHct: source,
            isDark: dark,
          ),
          ColorStyle.soft => DynamicScheme.tonalSpot(
            sourceColorHct: source,
            isDark: dark,
          ),
          ColorStyle.monochrome => DynamicScheme.monochrome(
            sourceColorHct: source,
            isDark: dark,
          ),
        };
  return _lastScheme = scheme;
}

final _successPalette = TonalPalette.fromHct(Hct.fromInt(0xFF4CAF50));

final _warningPalette = TonalPalette.fromHct(Hct.fromInt(0xFFFF9800));

TonalPalette _containerOf(TonalPalette palette) =>
    TonalPalette.of(palette.hue, min(palette.chroma, _statusContainerChroma));

final _successContainerPalette = _containerOf(_successPalette);

final _warningContainerPalette = _containerOf(_warningPalette);

/// The solid fill of each status and the content on it, built as the scheme's
/// [ColorStyle] builds its primary.
@immutable
class StatusFills {
  const StatusFills({
    required this.success,
    required this.onSuccess,
    required this.warning,
    required this.onWarning,
    required this.error,
    required this.onError,
  });

  factory StatusFills.vivid(Brightness brightness) =>
      brightness == Brightness.dark ? _vividDarkFills : _vividLightFills;

  final Color success;
  final Color onSuccess;
  final Color warning;
  final Color onWarning;
  final Color error;
  final Color onError;

  static StatusFills lerp(StatusFills a, StatusFills b, double t) =>
      identical(a, b)
      ? a
      : StatusFills(
          success: Color.lerp(a.success, b.success, t)!,
          onSuccess: Color.lerp(a.onSuccess, b.onSuccess, t)!,
          warning: Color.lerp(a.warning, b.warning, t)!,
          onWarning: Color.lerp(a.onWarning, b.onWarning, t)!,
          error: Color.lerp(a.error, b.error, t)!,
          onError: Color.lerp(a.onError, b.onError, t)!,
        );

  @override
  bool operator ==(Object other) =>
      other is StatusFills &&
      other.success == success &&
      other.onSuccess == onSuccess &&
      other.warning == warning &&
      other.onWarning == onWarning &&
      other.error == error &&
      other.onError == onError;

  @override
  int get hashCode =>
      Object.hash(success, onSuccess, warning, onWarning, error, onError);
}

StatusFills _vividFills(bool dark) {
  _Accent of(int seed) => _accent(Color(seed), Hct.fromInt(seed), dark);
  // iOS 27's systemGreen, systemOrange and systemRed.
  final success = of(0xFF34C759);
  final warning = of(0xFFFF8D28);
  final error = of(0xFFFF383C);
  return StatusFills(
    success: success.primary,
    onSuccess: success.onPrimary,
    warning: warning.primary,
    onWarning: warning.onPrimary,
    error: error.primary,
    onError: error.onPrimary,
  );
}

final _vividLightFills = _vividFills(false);

final _vividDarkFills = _vividFills(true);

extension ColorExtension on Color {
  Color get opacity80 {
    return withValues(alpha: 0.8);
  }

  Color get opacity60 {
    return withValues(alpha: 0.6);
  }

  Color get opacity50 {
    return withValues(alpha: 0.5);
  }

  Color get opacity38 {
    return withValues(alpha: 0.38);
  }

  Color get opacity30 {
    return withValues(alpha: 0.3);
  }

  Color get opacity12 {
    return withValues(alpha: 0.12);
  }

  Color get opacity15 {
    return withValues(alpha: 0.15);
  }

  Color get opacity10 {
    return withValues(alpha: 0.1);
  }

  Color get opacity0 {
    return withValues(alpha: 0);
  }

  double get tone => Hct.fromInt(toARGB32()).tone;

  Color shiftTone(double delta) {
    final hct = Hct.fromInt(toARGB32());
    return Color(
      Hct.from(
        hct.hue,
        hct.chroma,
        clampDouble(hct.tone + delta, 0, 100),
      ).toInt(),
    );
  }

  String get hex {
    final value = toARGB32();
    final red = (value >> 16) & 0xFF;
    final green = (value >> 8) & 0xFF;
    final blue = value & 0xFF;
    return '#${red.toRadixString(16).padLeft(2, '0')}'
            '${green.toRadixString(16).padLeft(2, '0')}'
            '${blue.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();
  }
}

extension ColorSchemeExtension on ColorScheme {
  ColorScheme toPureBlack(bool isPureBlack) {
    if (!isPureBlack || brightness != Brightness.dark) {
      return this;
    }
    final shift = surface.tone;
    Color lower(Color color) => color.shiftTone(-shift);

    return copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: lower(surfaceContainerLow),
      surfaceContainer: lower(surfaceContainer),
      surfaceContainerHigh: lower(surfaceContainerHigh),
      surfaceContainerHighest: lower(surfaceContainerHighest),
      surfaceBright: lower(surfaceBright),
    );
  }

  /// How far iOS 27 dims behind a sheet, as far as behind an alert.
  Color get modalScrim => alertScrim;

  /// How far iOS 27 dims behind an alert.
  Color get alertScrim =>
      scrim.withValues(alpha: brightness == Brightness.dark ? 0.48 : 0.2);

  /// iOS 27's systemRed, which an alert's destructive action takes.
  Color get destructive =>
      Color(brightness == Brightness.dark ? 0xFFFF4245 : 0xFFFF383C);

  Color _toneOf(TonalPalette palette, int light, int dark) =>
      Color(palette.get(brightness == Brightness.dark ? dark : light));

  Color get success => _toneOf(_successPalette, 40, 80);

  Color get successFill => statusFills.success;

  Color get onSuccessFill => statusFills.onSuccess;

  Color get successContainer => _toneOf(_successContainerPalette, 90, 30);

  Color get onSuccessContainer => _toneOf(_successPalette, 30, 90);

  Color get warning => _toneOf(_warningPalette, 40, 80);

  Color get warningFill => statusFills.warning;

  Color get onWarningFill => statusFills.onWarning;

  Color get warningContainer => _toneOf(_warningContainerPalette, 90, 30);

  Color get onWarningContainer => _toneOf(_warningPalette, 30, 90);

  Color get errorFill => statusFills.error;

  Color get onErrorFill => statusFills.onError;
}
