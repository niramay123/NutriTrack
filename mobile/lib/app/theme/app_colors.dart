import 'package:material_ui/material_ui.dart';

/// Authoritative color tokens extracted from Figma file `Nutritrack`
/// (`ZJc3IGBo79I4TlMSBdTzor`, Page 1).
abstract final class AppColors {
  // Brand & Surfaces
  static const Color primary = Color(0xFF104D3A);
  static const Color primaryContainer = Color(0xFFDDF2E7);
  static const Color primaryAccent = Color(0xFF16665D);

  // Dark hero card / splash foregrounds
  static const Color heroBadgeBg = Color(0xFFBFE8D8);
  static const Color heroMutedText = Color(0xFFCCE5DC);
  static const Color heroGestureHandle = Color(0xFFC8E2D7);
  static const Color heroSamText = Color(0xFFFFD5D5);
  static const Color heroMamText = Color(0xFFFFE0A5);
  static const Color heroNormalText = Color(0xFFBDEDD1);

  // Neutral surfaces & borders
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF3F7F5);
  static const Color surfaceIconTile = Color(0xFFF5F8F6);
  static const Color border = Color(0xFFDEE8E2);
  static const Color navBorder = Color(0xFFE0E8E3);
  static const Color progressTrack = Color(0xFFD8E6DE);

  // Ink
  static const Color textPrimary = Color(0xFF142D25);
  static const Color textSecondary = Color(0xFF50645B);

  // Semantic classification & status badges
  static const Color samBg = Color(0xFFFDE8E8);
  static const Color samText = Color(0xFFA72E35);

  static const Color mamBg = Color(0xFFFFF0D6);
  static const Color mamText = Color(0xFF815106);

  static const Color normalBg = primaryContainer;
  static const Color normalText = primary;

  static const Color notAssessedBg = surfaceMuted;
  static const Color notAssessedText = textSecondary;

  // Report distribution bar segments
  static const Color chartSam = Color(0xFFC54C52);
  static const Color chartMam = Color(0xFFD09239);
  static const Color chartNormal = Color(0xFF34856B);
  static const Color chartNotAssessed = Color(0xFF82968B);
}
