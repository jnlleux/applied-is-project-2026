import 'package:material_ui/material_ui.dart';

import '../../main.dart';
import 'catalog_screen.dart';
import 'customer_profile_screen.dart';
import 'my_rentals_screen.dart';

/// Customer interface: catalogue, own bookings, profile.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final api = SessionScope.of(context).api!;
    final pages = [
      CatalogScreen(onBooked: () => _go(1)),
      const MyRentalsScreen(),
      const CustomerProfileScreen(),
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
                        Expanded(child: Text('Офлайн: брондау қолжетімсіз, сақталған деректер көрсетілуде')),
                      ]),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(child: KeyedSubtree(key: ValueKey(_index), child: pages[_index])),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car), label: 'Каталог'),
          NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Брондарым'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Профиль'),
        ],
      ),
    );
  }
}
