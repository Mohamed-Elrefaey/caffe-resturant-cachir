import 'package:flutter/material.dart';

import '../../core/keyboard/keyboard_navigation.dart';
import '../../core/theme/app_colors.dart';
import '../orders/presentation/pos_screen.dart';
import '../tables/presentation/floor_plan_screen.dart';

/// Service workspace: a side rail to switch instantly between tables,
/// takeaway and delivery. Each section has its own navigator, so opening a
/// table's order stays inside the workspace and each section keeps its place.
class ServiceWorkspace extends StatefulWidget {
  const ServiceWorkspace({super.key, this.initial = 0});

  /// 0 = tables, 1 = takeaway, 2 = delivery.
  final int initial;

  @override
  State<ServiceWorkspace> createState() => _ServiceWorkspaceState();
}

class _ServiceWorkspaceState extends State<ServiceWorkspace> {
  late int _index = widget.initial;

  /// Bumped when a section's root page is popped (e.g. after a payment), so a
  /// fresh screen replaces it instead of leaving the section empty.
  final _versions = [0, 0, 0];
  final _navigators = List.generate(3, (_) => GlobalKey<NavigatorState>());
  NavigatorState? _active() => _navigators[_index].currentState;

  @override
  void initState() {
    super.initState();
    InnerNavigator.current = _active;
  }

  @override
  void dispose() {
    if (InnerNavigator.current == _active) InnerNavigator.current = null;
    super.dispose();
  }

  static const _sections = [
    (Icons.table_restaurant_outlined, Icons.table_restaurant, 'الطاولات'),
    (Icons.takeout_dining_outlined, Icons.takeout_dining, 'تيك أواي'),
    (Icons.delivery_dining_outlined, Icons.delivery_dining, 'دليفري'),
  ];

  Widget _root(int i) => switch (i) {
    0 => const FloorPlanScreen(),
    1 => const PosScreen(mode: PosMode.takeaway),
    _ => const PosScreen(mode: PosMode.delivery),
  };

  void _select(int i) {
    if (i == _index) {
      // Tapping the open section returns to its first screen.
      _navigators[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: _select,
            labelType: NavigationRailLabelType.all,
            minWidth: 92,
            groupAlignment: -0.9,
            // Solid surface + gold outline: translucent gold over navy looked muddy.
            indicatorColor: AppColors.charcoalLighter,
            indicatorShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppColors.gold),
            ),
            selectedIconTheme: const IconThemeData(
              color: AppColors.gold,
              size: 28,
            ),
            unselectedIconTheme: const IconThemeData(size: 26),
            leading: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: IconButton(
                tooltip: 'الرئيسية',
                icon: const Icon(Icons.home_outlined),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            destinations: [
              for (final (icon, selected, label) in _sections)
                NavigationRailDestination(
                  icon: Icon(icon),
                  selectedIcon: Icon(selected),
                  label: Text(label),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                for (var i = 0; i < 3; i++)
                  HeroControllerScope.none(
                    child: Navigator(
                      key: _navigators[i],
                      pages: [
                        MaterialPage(
                          key: ValueKey('section-$i-${_versions[i]}'),
                          child: _root(i),
                        ),
                      ],
                      onDidRemovePage: (_) => setState(() => _versions[i]++),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
