import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `01 · Splash` (node 2:2).
/// Routes returning signed-in staff directly to Home (offline-first);
/// otherwise routes to Login.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.autoAdvance = true});

  final bool autoAdvance;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  Timer? _timer;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoAdvance) {
      _timer = Timer(const Duration(milliseconds: 1400), _goNext);
    }
  }

  Future<void> _goNext() async {
    if (_navigated || !mounted) return;
    _navigated = true;
    var destination = '/login';
    if (ref.read(authClientProvider).isConfigured) {
      try {
        final hasSession =
            await ref.read(secureStoreProvider).hasStoredSession();
        if (hasSession) destination = '/home';
      } catch (_) {
        destination = '/login';
      }
    }
    if (mounted) context.go(destination);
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
          onTap: _goNext,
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
