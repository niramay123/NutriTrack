import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';

/// Figma frame `02 · Login` (node 2:14).
/// Phase 1 preview only — navigates to Home without live backend auth.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _staffIdController = TextEditingController(text: 'AWC-STAFF-014');
  final _passwordController = TextEditingController(text: '••••••••••');
  bool _obscurePassword = true;

  @override
  void dispose() {
    _staffIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.lightOverlay,
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              50,
              AppSpacing.screenX,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const NtIconTile(
                  size: 56,
                  radius: 18,
                  backgroundColor: AppColors.primaryContainer,
                  child: NtSvgIcon(NtAssets.brandLogin, size: 28),
                ),
                const SizedBox(height: AppSpacing.formGap),
                const NtEyebrow('NUTRITRACK'),
                const SizedBox(height: 6),
                const Text('Welcome back', style: AppTypography.displayTitle),
                const SizedBox(height: 6),
                const Text(
                  'Sign in with your staff account to continue screening.',
                  style: AppTypography.body,
                ),
                const SizedBox(height: AppSpacing.formGap),
                NtLabeledField(
                  label: 'Staff ID',
                  child: NtTextField(
                    controller: _staffIdController,
                    hintText: 'Enter staff ID',
                  ),
                ),
                const SizedBox(height: AppSpacing.formGap),
                NtLabeledField(
                  label: 'Password',
                  child: NtTextField(
                    controller: _passwordController,
                    hintText: 'Enter password',
                    obscureText: _obscurePassword,
                    suffixIcon: IconButton(
                      tooltip:
                          _obscurePassword ? 'Show password' : 'Hide password',
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      icon: const NtSvgIcon(NtAssets.eye, size: 18),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.formGap),
                NtPrimaryButton(
                  label: 'Sign in',
                  onPressed: () => context.go('/home'),
                ),
                const SizedBox(height: AppSpacing.formGap),
                const NtNoticeCard(
                  eyebrow: 'DESIGNED FOR FIELD WORK',
                  message:
                      'After your first sign-in, you can save screenings offline on this device.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
