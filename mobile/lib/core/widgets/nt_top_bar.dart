import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import 'nt_svg_icon.dart';

class NtRoundIconButton extends StatelessWidget {
  const NtRoundIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.backgroundColor = AppColors.surfaceIconTile,
  });

  final Widget icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(AppRadii.iconTileLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.iconTileLg),
        child: SizedBox(width: 44, height: 44, child: Center(child: icon)),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

class NtBackAppBar extends StatelessWidget implements PreferredSizeWidget {
  const NtBackAppBar({
    super.key,
    required this.title,
    required this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Size get preferredSize => const Size.fromHeight(AppSpacing.topBarHeight);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: AppSpacing.topBarHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
        child: Row(
          children: [
            NtRoundIconButton(
              icon: const NtSvgIcon(NtAssets.back, size: 20),
              onTap: onBack,
              tooltip: 'Back',
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.appBarTitle,
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class NtTabHeaderBar extends StatelessWidget {
  const NtTabHeaderBar({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: AppSpacing.topBarHeight,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenX),
        child: Row(
          children: [
            if (leading != null) ...[
              leading!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.tabTitle,
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
