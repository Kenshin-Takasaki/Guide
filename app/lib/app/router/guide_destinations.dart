import 'package:material_ui/material_ui.dart';

/// 設計書 §4.1 のメイン画面9つ。
///
/// 通常時は線画（outlined）、選択中のみ塗りつぶしで統一する（MASTER.md §7）。
enum GuideDestination {
  home(
    path: '/',
    label: 'ホーム',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  ),
  calendar(
    path: '/calendar',
    label: 'カレンダー',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month,
  ),
  tasks(
    path: '/tasks',
    label: 'タスク',
    icon: Icons.check_box_outlined,
    selectedIcon: Icons.check_box,
  ),
  recurrences(
    path: '/recurrences',
    label: '固定日程',
    icon: Icons.repeat_outlined,
    selectedIcon: Icons.repeat,
  ),
  shifts(
    path: '/shifts',
    label: 'シフト',
    icon: Icons.work_outline,
    selectedIcon: Icons.work,
  ),
  classroom(
    path: '/classroom',
    label: 'Classroom',
    icon: Icons.school_outlined,
    selectedIcon: Icons.school,
  ),
  muse(
    path: '/muse',
    label: 'Muse',
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome,
  ),
  statistics(
    path: '/statistics',
    label: '統計',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart,
  ),
  settings(
    path: '/settings',
    label: '設定',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
  );

  const GuideDestination({
    required this.path,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// 上部グループ（設定以外の8項目）。
  static const List<GuideDestination> primaryItems = [
    home,
    calendar,
    tasks,
    recurrences,
    shifts,
    classroom,
    muse,
    statistics,
  ];
}
