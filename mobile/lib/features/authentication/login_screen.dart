import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/auth/auth_client.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `02 · Login` (node 2:14) — wired to real Spring Boot JWT auth
/// when `NUTRITRACK_API_BASE_URL` is configured.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _staffIdController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  bool _slowWakeHint = false;
  String? _errorMessage;
  Timer? _wakeTimer;

  @override
  void dispose() {
    _wakeTimer?.cancel();
    _staffIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_submitting) return;
    final authClient = ref.read(authClientProvider);
    if (!authClient.isConfigured) {
      // Local/preview builds without a backend URL continue in local-only mode.
      context.go('/home');
      return;
    }

    setState(() {
      _submitting = true;
      _slowWakeHint = false;
      _errorMessage = null;
    });
    _wakeTimer?.cancel();
    _wakeTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _submitting) {
        setState(() => _slowWakeHint = true);
      }
    });

    try {
      await authClient.login(
        staffId: _staffIdController.text,
        password: _passwordController.text,
        deviceId: ref.read(deviceIdProvider),
      );
      ref.invalidate(authSessionProvider);
      if (mounted) context.go('/home');
    } on AuthException catch (e) {
      if (mounted) setState(() => _errorMessage = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'Could not sign in right now. Please try again.',
        );
      }
    } finally {
      _wakeTimer?.cancel();
      if (mounted) {
        setState(() {
          _submitting = false;
          _slowWakeHint = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConfigured = ref.watch(authClientProvider).isConfigured;
    final host = isConfigured
        ? Uri.tryParse(ref.watch(apiBaseUrlProvider))?.host ?? 'cloud server'
        : null;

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
                    hintText: 'e.g. ADMIN-001',
                    textInputAction: TextInputAction.next,
                  ),
                ),
                const SizedBox(height: AppSpacing.formGap),
                NtLabeledField(
                  label: 'Password',
                  child: NtTextField(
                    controller: _passwordController,
                    hintText: 'Enter password',
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _signIn(),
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
                if (_errorMessage != null) ...[
                  const SizedBox(height: 12),
                  NtTintCard(
                    color: AppColors.samBg,
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _errorMessage!,
                      style: AppTypography.captionBold
                          .copyWith(color: AppColors.samText),
                    ),
                  ),
                ],
                if (_slowWakeHint) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Waking up server (free tier may take up to 60 seconds)…',
                    style: AppTypography.caption,
                  ),
                ],
                const SizedBox(height: AppSpacing.formGap),
                NtPrimaryButton(
                  label: _submitting ? 'Signing in…' : 'Sign in',
                  onPressed: _submitting ? null : _signIn,
                ),
                const SizedBox(height: AppSpacing.formGap),
                NtNoticeCard(
                  eyebrow: isConfigured ? 'CLOUD SYNC ENABLED' : 'LOCAL MODE',
                  message: isConfigured
                      ? 'Authenticates securely with $host. After your first sign-in, screenings save offline and sync to PostgreSQL.'
                      : 'No server URL configured in this build — continuing stays strictly on this device.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
