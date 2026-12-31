import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_svg_icon.dart';

/// Figma frame `01 · Splash` (node 2:2).
/// Auto-navigates to Login after delay (`AFTER_DELAY -> 2:14`).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.autoAdvance = true});

  final bool autoAdvance;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.autoAdvance) {
      _timer = Timer(const Duration(milliseconds: 1400), () {
        if (mounted) context.go('/login');
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.splashOverlay,
      child: Scaffold(
        backgroundColor: AppColors.primary,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go('/login'),
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.screenX,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(27),
                            ),
                            child: const NtSvgIcon(
                              NtAssets.brandSplash,
                              size: 46,
                            ),
                          ),
                          const SizedBox(height: 19),
                          const Text(
                            'NutriTrack',
                            style: AppTypography.splashWordmark,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Child nutrition screening\nand follow-up',
                            textAlign: TextAlign.center,
                            style: AppTypography.cardTitle.copyWith(
                              fontWeight: FontWeight.w500,
                              color: AppColors.heroMutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Text(
                    'ANGANWADI FIELD WORKSPACE',
                    style: AppTypography.eyebrow.copyWith(
                      color: AppColors.heroMutedText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
