import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.child});

  final Widget child;

  static const _tabs = [
    (path: '/cases', icon: Icons.bloodtype_outlined, label: 'الحالات'),
    (path: '/search', icon: Icons.search, label: 'البحث'),
    (path: '/requests', icon: Icons.inbox_outlined, label: 'الطلبات'),
    (path: '/chat', icon: Icons.chat_bubble_outline, label: 'المحادثات'),
    (path: '/profile', icon: Icons.person_outline, label: 'حسابي'),
  ];

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _tabs.indexWhere((t) => location.startsWith(t.path));
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index < 0 ? 0 : index,
        onDestinationSelected: (i) => context.go(_tabs[i].path),
        destinations: [for (final tab in _tabs) NavigationDestination(icon: Icon(tab.icon), label: tab.label)],
      ),
    );
  }
}
