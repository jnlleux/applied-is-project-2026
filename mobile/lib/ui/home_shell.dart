import 'package:material_ui/material_ui.dart';

import '../main.dart';
import 'cars_screen.dart';
import 'clients_screen.dart';
import 'dashboard_screen.dart';
import 'profile_screen.dart';
import 'rentals_screen.dart';

/// Bottom navigation between the five main sections + offline banner.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api!;
    final pages = [
      DashboardScreen(onOpenTab: _go),
      const CarsScreen(),
      const RentalsScreen(),
      const ClientsScreen(),
      const ProfileScreen(),
    ];
    return Scaffold(
      body: Column(children: [
        ValueListenableBuilder<bool>(
          valueListenable: api.offline,
          builder: (context, offline, _) => offline
              ? Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: const SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(children: [
                        Icon(Icons.wifi_off, size: 18),
                        SizedBox(width: 8),
                        Expanded(child: Text('Офлайн: соңғы сақталған деректер көрсетілуде')),
                      ]),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        // Each tab is rebuilt when opened, so it always shows fresh server data.
        Expanded(child: KeyedSubtree(key: ValueKey(_index), child: pages[_index])),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Басты'),
          NavigationDestination(
              icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Көліктер'),
          NavigationDestination(
              icon: Icon(Icons.event_note_outlined), selectedIcon: Icon(Icons.event_note), label: 'Брондар'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Клиенттер'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Профиль'),
        ],
      ),
    );
  }
}
