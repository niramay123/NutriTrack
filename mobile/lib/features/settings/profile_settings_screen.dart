import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `13 · Profile and settings` (node 2:277) — live SQLite counts,
/// immutable audit trail link, and unsynced-queue sign-out safety warning.
class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  Future<void> _confirmSignOut(
    BuildContext context,
    WidgetRef ref,
    int unsyncedCount,
  ) async {
    if (unsyncedCount > 0) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Unsynced records on device'),
          content: Text(
            'You have $unsyncedCount unsynced record${unsyncedCount == 1 ? "" : "s"} waiting in the queue. '
            'Your local data will stay on this device, and you can sign back in to sync.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Stay signed in'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
      if (proceed != true) return;
    }
    await ref.read(authClientProvider).logout();
    ref.invalidate(authSessionProvider);
    if (context.mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final awcs = ref.watch(dbAwcListProvider).value ?? const [];
    final syncSnap = ref.watch(syncStatusProvider).value;
    final waiting = syncSnap?.waitingCount ?? 0;
    final session = ref.watch(authSessionProvider).value;
    final roleLabel = (session?.role ?? 'LOCAL MODE').replaceAll('_', ' ');
    final displayName = session?.fullName ?? 'NutriTrack Staff';
    final staffSubtitle = session == null
        ? 'Device ${ref.watch(deviceIdProvider)}'
        : '${session.staffId} · Device ${ref.watch(deviceIdProvider)}';

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Profile & settings',
        onBack: () => context.pop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenX,
          8,
          AppSpacing.screenX,
          24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NtTintCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const NtIconTile(
                    size: 56,
                    radius: 16,
                    backgroundColor: AppColors.heroBadgeBg,
                    child: NtSvgIcon(NtAssets.user, size: 24),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        NtEyebrow(roleLabel),
                        const SizedBox(height: 3),
                        Text(
                          displayName,
                          style: AppTypography.appBarTitle,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          staffSubtitle,
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Workspace', style: AppTypography.sectionTitle),
            const SizedBox(height: 10),
            NtCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsRow(
                    icon: const NtSvgIcon(NtAssets.pin, size: 19),
                    title: 'Assigned centres',
                    subtitle: '${awcs.length} Anganwadi centres',
                    onTap: () => context.push('/awc-selection'),
                  ),
                  const Divider(indent: 14, endIndent: 14),
                  _SettingsRow(
                    icon: const NtSvgIcon(NtAssets.sync, size: 19),
                    title: 'Offline & synchronisation',
                    subtitle: waiting == 0
                        ? 'All saved records synced'
                        : '$waiting record${waiting == 1 ? "" : "s"} waiting to sync',
                    onTap: () => context.push('/sync'),
                  ),
                  const Divider(indent: 14, endIndent: 14),
                  _SettingsRow(
                    icon: const Icon(
                      Icons.upload_file_outlined,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    title: 'Import Excel workbook',
                    subtitle: 'Map SAM & MAM sheets safely',
                    onTap: () => context.push('/imports'),
                  ),
                  const Divider(indent: 14, endIndent: 14),
                  _SettingsRow(
                    icon: const Icon(
                      Icons.compare_arrows_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    title: 'Duplicate review queue',
                    subtitle: 'Confirm spelling & Visit 2 matches',
                    onTap: () => context.push('/duplicates'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('Security & account', style: AppTypography.sectionTitle),
            const SizedBox(height: 10),
            NtCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _SettingsRow(
                    icon: const Icon(
                      Icons.history_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    title: 'Audit trail',
                    subtitle: 'View immutable local activity log',
                    onTap: () => context.push('/admin/audit'),
                  ),
                  const Divider(indent: 14, endIndent: 14),
                  const _SettingsRow(
                    icon: Icon(
                      Icons.lock_outline_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    title: 'Role & device security',
                    subtitle: 'Keystore tokens · Backups disabled · TLS enforced',
                    onTap: null,
                  ),
                  const Divider(indent: 14, endIndent: 14),
                  _SettingsRow(
                    icon: const Icon(
                      Icons.logout_rounded,
                      size: 19,
                      color: AppColors.primary,
                    ),
                    title: 'Sign out',
                    subtitle: 'Clear session tokens safely',
                    onTap: () => _confirmSignOut(context, ref, waiting),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const NtEyebrow('NUTRITRACK'),
            const SizedBox(height: 3),
            const Text(
              'Child nutrition field workspace',
              style: AppTypography.caption,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            NtIconTile(size: 38, radius: AppRadii.iconTile, child: icon),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.cardTitle),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTypography.caption),
                ],
              ),
            ),
            if (onTap != null)
              const NtSvgIcon(NtAssets.chevronRight, size: 17),
          ],
        ),
      ),
    );
  }
}
