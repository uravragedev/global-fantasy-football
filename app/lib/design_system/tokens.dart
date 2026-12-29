import 'package:flutter/painting.dart';

/// Colour tokens from docs/05-ui-ux.md 5.2. The only file with raw hex values.
abstract final class AppColors {
  static const base = Color(0xFFFFFFFF);
  static const surface = Color(0xFFEEF4FF);
  static const raised = Color(0xFFDCE8FD);
  static const line = Color(0xFF6480B3);
  static const text = Color(0xFF0B1F4B);
  static const muted = Color(0xFF4A5E87);
  static const faint = Color(0xFF52668F);

  /// Main actions, the captain and the active tab: blue on white.
  static const accent = Color(0xFF1452CC);
  static const onAccent = Color(0xFFFFFFFF);

  static const up = Color(0xFF00705F);
  static const down = Color(0xFFB23C00);
  static const danger = Color(0xFFC0272D);
  static const live = Color(0xFF0A7440);

  static const pitch = Color(0xFF3A9E5E);
  static const pitchLine = Color(0x80FFFFFF);

  /// Laid over cards that cannot be chosen.
  static const veil = Color(0x99FFFFFF);
  static const shadow = Color(0x660B1F4B);
  static const shirtShade = Color(0x24000000);

  static const rarityRare = Color(0xFF1452CC);
  static const rarityEpic = Color(0xFF7A35C4);
  static const rarityLegendary = Color(0xFF8A5200);

  /// Fixture difficulty 1 (easy) to 5 (hard). Dark text on every step.
  static const List<Color> difficulty = [
    Color(0xFF7FE3CF),
    Color(0xFFB9E3FF),
    Color(0xFFDDE4F0),
    Color(0xFFFFD0B0),
    Color(0xFFFFA67A),
  ];
  static const Color onDifficulty = text;
}

abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  static const minTouchTarget = 48.0;
}

abstract final class AppRadius {
  static const chip = Radius.circular(6);
  static const card = Radius.circular(12);
  static const sheet = Radius.circular(20);
}

abstract final class AppMotion {
  static const pickUp = Duration(milliseconds: 120);
  static const drop = Duration(milliseconds: 220);
}

/// Text styles from docs/05-ui-ux.md 5.2. Figures always line up.
abstract final class AppText {
  static const List<FontFeature> _figures = [FontFeature.tabularFigures()];

  static const score = TextStyle(
    fontFamily: 'Barlow Condensed',
    fontWeight: FontWeight.w700,
    fontSize: 44,
    height: 1,
    color: AppColors.text,
    fontFeatures: _figures,
  );
  static const title = TextStyle(
    fontFamily: 'Barlow Condensed',
    fontWeight: FontWeight.w600,
    fontSize: 26,
    height: 30 / 26,
    color: AppColors.text,
    fontFeatures: _figures,
  );
  static const heading = TextStyle(
    fontFamily: 'Barlow',
    fontWeight: FontWeight.w600,
    fontSize: 18,
    height: 24 / 18,
    color: AppColors.text,
    fontFeatures: _figures,
  );
  static const body = TextStyle(
    fontFamily: 'Barlow',
    fontWeight: FontWeight.w400,
    fontSize: 16,
    height: 24 / 16,
    color: AppColors.text,
    fontFeatures: _figures,
  );
  static const label = TextStyle(
    fontFamily: 'Barlow',
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 18 / 14,
    color: AppColors.text,
    fontFeatures: _figures,
  );
  static const micro = TextStyle(
    fontFamily: 'Barlow',
    fontWeight: FontWeight.w500,
    fontSize: 12,
    height: 16 / 12,
    color: AppColors.text,
    fontFeatures: _figures,
  );
}
