import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../main.dart';
import 'client_details_screen.dart';
import 'client_form_screen.dart';
import 'common.dart';

enum ClientSort { nameAsc, nameDesc, mostRentals }

/// Clients list: search by name or licence, sort, open card, add (admin).
class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final _search = TextEditingController();
  Snapshot? _data;
  String? _error;
  ClientSort _sort = ClientSort.nameAsc;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _error = null);
    try {
      final d = await Snapshot.load(SessionScope.read(context).api!);
      if (mounted) setState(() => _data = d);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _delete(Client c) async {
    if (!await confirm(context, 'Клиентті өшіру', '${c.fullName} өшірілсін бе?')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteClient(c.id);
      if (!mounted) return;
      notify(context, 'Клиент өшірілді');
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Клиенттің брондары бар, алдымен оларды өшіріңіз' : e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Клиенттер'),
        actions: [
          PopupMenuButton<ClientSort>(
            tooltip: 'Сұрыптау',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) => setState(() => _sort = s),
            itemBuilder: (_) => const [
              PopupMenuItem(value: ClientSort.nameAsc, child: Text('Аты А → Я')),
              PopupMenuItem(value: ClientSort.nameDesc, child: Text('Аты Я → А')),
              PopupMenuItem(value: ClientSort.mostRentals, child: Text('Брондар саны')),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              key: const Key('client_search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Аты-жөні немесе куәлік нөмірі',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              key: const Key('add_client'),
              onPressed: () async {
                if (await openScreen(context, const ClientFormScreen())) _load();
              },
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Қосу'),
            )
          : null,
      body: _body(isAdmin),
    );
  }

  Widget _body(bool isAdmin) {
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final q = _search.text.trim().toLowerCase();
    final list = data.clients
        .where((c) => q.isEmpty || '${c.fullName} ${c.licenseNumber}'.toLowerCase().contains(q))
        .toList();
    int count(Client c) => data.rentalsOfClient(c.id).length;
    switch (_sort) {
      case ClientSort.nameAsc:
        list.sort((a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
      case ClientSort.nameDesc:
        list.sort((a, b) => b.fullName.toLowerCase().compareTo(a.fullName.toLowerCase()));
      case ClientSort.mostRentals:
        list.sort((a, b) => count(b).compareTo(count(a)));
    }
    if (list.isEmpty) {
      return EmptyView(Icons.person_search, q.isEmpty ? 'Клиенттер әлі жоқ' : '«${_search.text}» табылмады');
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 96),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final c = list[i];
          final initials = c.fullName.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0]).join().toUpperCase();
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: ListTile(
              leading: CircleAvatar(child: Text(initials)),
              title: Text(c.fullName),
              subtitle: Text('Куәлік: ${c.licenseNumber} · брондар: ${count(c)}'),
              onTap: () => openDetails(context, ClientDetailsScreen(clientId: c.id)).then((_) => _load()),
              trailing: isAdmin
                  ? PopupMenuButton<String>(
                      onSelected: (a) async {
                        if (a == 'edit' && await openScreen(context, ClientFormScreen(client: c))) _load();
                        if (a == 'delete') _delete(c);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Өңдеу')),
                        PopupMenuItem(value: 'delete', child: Text('Өшіру')),
                      ],
                    )
                  : const Icon(Icons.chevron_right),
            ),
          );
        },
      ),
    );
  }
}
