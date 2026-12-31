import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

class NtSvgIcon extends StatelessWidget {
  const NtSvgIcon(
    this.assetPath, {
    super.key,
    this.size = 20,
    this.color,
    this.semanticsLabel,
  });

  final String assetPath;
  final double size;
  final Color? color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      assetPath,
      width: size,
      height: size,
      semanticsLabel: semanticsLabel,
      colorFilter:
          color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
    );
  }
}

abstract final class NtAssets {
  static const String brandSplash = 'assets/icons/brand_splash.svg';
  static const String brandLogin = 'assets/icons/brand_login.svg';
  static const String brandHome = 'assets/icons/brand_home.svg';
  static const String eye = 'assets/icons/eye.svg';
  static const String user = 'assets/icons/user.svg';
  static const String pin = 'assets/icons/pin.svg';
  static const String chevronRight = 'assets/icons/chevron_right.svg';
  static const String chevronRightAccent =
      'assets/icons/chevron_right_accent.svg';
  static const String chevronRightSm = 'assets/icons/chevron_right_sm.svg';
  static const String sync = 'assets/icons/sync.svg';
  static const String navHome = 'assets/icons/nav_home.svg';
  static const String navHomeActive = 'assets/icons/nav_home_active.svg';
  static const String navChildren = 'assets/icons/nav_children.svg';
  static const String navChildrenActive =
      'assets/icons/nav_children_active.svg';
  static const String navFollowups = 'assets/icons/nav_followups.svg';
  static const String navFollowupsActive =
      'assets/icons/nav_followups_active.svg';
  static const String navReports = 'assets/icons/nav_reports.svg';
  static const String navReportsActive = 'assets/icons/nav_reports_active.svg';
  static const String reportTop = 'assets/icons/report_top.svg';
  static const String search = 'assets/icons/search.svg';
  static const String searchMuted = 'assets/icons/search_muted.svg';
  static const String back = 'assets/icons/back.svg';
  static const String chevronDown = 'assets/icons/chevron_down.svg';
  static const String chevronDownSm = 'assets/icons/chevron_down_sm.svg';
}
