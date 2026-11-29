// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});
  final String location;
  final Widget child;

  static const destinations = [
    ('/home', 'Home', Icons.home_outlined),
    ('/tools', 'Tools', Icons.grid_view_outlined),
    ('/files', 'Files', Icons.folder_outlined),
    ('/history', 'History', Icons.history),
    ('/settings', 'Settings', Icons.settings_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final index = destinations
        .indexWhere((item) => item.$1 == location)
        .clamp(0, destinations.length - 1);
    return Scaffold(
      body: SafeArea(child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => context.go(destinations[value].$1),
        destinations: [
          for (final item in destinations)
            NavigationDestination(icon: Icon(item.$3), label: item.$2)
        ],
      ),
    );
  }
}
