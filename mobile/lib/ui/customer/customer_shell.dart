import 'package:material_ui/material_ui.dart';

import '../../main.dart';
import '../tr.dart';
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
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: Row(children: [
                        const Icon(Icons.wifi_off, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tr(context, 'Офлайн: брондау қолжетімсіз, сақталған деректер көрсетілуде'))),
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
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.directions_car_outlined),
              selectedIcon: const Icon(Icons.directions_car),
              label: tr(context, 'Каталог')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: tr(context, 'Брондарым')),
          NavigationDestination(
              icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: tr(context, 'Профиль')),
        ],
      ),
    );
  }
}
