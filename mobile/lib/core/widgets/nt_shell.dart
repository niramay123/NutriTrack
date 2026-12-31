import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import 'nt_svg_icon.dart';

/// Four-tab primary navigation shell matching Figma (`Home`, `Children`,
/// `Follow-ups`, `Reports`) with 62px bar height and `54×28` active pill.
class NtNavigationShell extends StatelessWidget {
  const NtNavigationShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onSelectTab(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = navigationShell.currentIndex;
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.navBorder)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: AppSpacing.bottomNavHeight,
            child: Row(
              children: [
                _NavTabItem(
                  label: 'Home',
                  icon: current == 0
                      ? NtAssets.navHomeActive
                      : NtAssets.navHome,
                  active: current == 0,
                  onTap: () => _onSelectTab(0),
                ),
                _NavTabItem(
                  label: 'Children',
                  icon: current == 1
                      ? NtAssets.navChildrenActive
                      : NtAssets.navChildren,
                  active: current == 1,
                  onTap: () => _onSelectTab(1),
                ),
                _NavTabItem(
                  label: 'Follow-ups',
                  icon: current == 2
                      ? NtAssets.navFollowupsActive
                      : NtAssets.navFollowups,
                  active: current == 2,
                  onTap: () => _onSelectTab(2),
                ),
                _NavTabItem(
                  label: 'Reports',
                  icon: current == 3
                      ? NtAssets.navReportsActive
                      : NtAssets.navReports,
                  active: current == 3,
                  onTap: () => _onSelectTab(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String icon;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 54,
              height: 28,
              decoration: BoxDecoration(
                color:
                    active ? AppColors.primaryContainer : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadii.navPill),
              ),
              alignment: Alignment.center,
              child: NtSvgIcon(icon, size: 19),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: active
                  ? AppTypography.navLabelActive
                  : AppTypography.navLabelInactive,
            ),
          ],
        ),
      ),
    );
  }
}
