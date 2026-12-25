import 'package:flutter/painting.dart';

/// Colour tokens from docs/05-ui-ux.md 5.2. The only file with raw hex values.
abstract final class AppColors {
  static const base = Color(0xFF0A2A66);
  static const surface = Color(0xFF123A82);
  static const raised = Color(0xFF1B4A9C);
  static const line = Color(0xFF8FADE0);
  static const text = Color(0xFFFFFFFF);
  static const muted = Color(0xFFC6D6F2);
  static const faint = Color(0xFFB3C6E8);

  /// Main actions, the captain and the active tab: white on blue.
  static const accent = Color(0xFFFFFFFF);
  static const onAccent = Color(0xFF0A2A66);

  static const up = Color(0xFF5EEAD4);
  static const down = Color(0xFFFFB48A);
  static const danger = Color(0xFFFFABAB);
  static const live = Color(0xFF8CF5B5);

  static const pitch = Color(0xFF2A6AD4);
  static const pitchLine = Color(0x66FFFFFF);
  static const shadow = Color(0x99000000);
  static const shirtShade = Color(0x33000000);

  static const rarityRare = Color(0xFF9CCBFF);
  static const rarityEpic = Color(0xFFD6BEFF);
  static const rarityLegendary = Color(0xFFFFD166);

  /// Fixture difficulty 1 (easy) to 5 (hard). Dark text on every step.
  static const List<Color> difficulty = [
    Color(0xFF5EEAD4),
    Color(0xFFA9DBFF),
    Color(0xFFD3DDEE),
    Color(0xFFFFC9A6),
    Color(0xFFFF9F70),
  ];
  static const Color onDifficulty = base;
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
