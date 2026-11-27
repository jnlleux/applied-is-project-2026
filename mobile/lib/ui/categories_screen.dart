import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/snapshot.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'common.dart';

/// Categories and daily tariffs: list for everyone, add/edit/delete for admin.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  Snapshot? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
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

  Future<void> _edit([Category? c]) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => _CategoryDialog(category: c));
    if (saved == true) _load();
  }

  Future<void> _delete(Category c) async {
    if (!await confirm(context, 'Санатты өшіру', '«${c.name}» өшірілсін бе?')) return;
    if (!mounted) return;
    try {
      await SessionScope.read(context).api!.deleteCategory(c.id);
      if (!mounted) return;
      notify(context, 'Санат өшірілді');
      _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Бұл санатта көліктер бар, алдымен оларды ауыстырыңыз' : e.message,
          error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = SessionScope.of(context).isAdmin;
    final data = _data;
    return Scaffold(
      appBar: AppBar(title: const Text('Санаттар мен тарифтер')),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              key: const Key('add_category'),
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: const Text('Санат'))
          : null,
      body: _error != null
          ? ErrorView(message: _error!, onRetry: _load)
          : data == null
              ? const Center(child: CircularProgressIndicator())
              : data.categories.isEmpty
                  ? const EmptyView(Icons.sell_outlined, 'Санаттар жоқ')
                  : ListView(
                      padding: const EdgeInsets.only(top: 8, bottom: 96),
                      children: [
                        for (final c in [...data.categories]..sort((a, b) => a.dailyRate.compareTo(b.dailyRate)))
                          Card(
                            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            child: ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.sell_outlined)),
                              title: Text(c.name),
                              subtitle: Text('${money(c.dailyRate)} / тәулік · '
                                  '${data.cars.where((car) => car.categoryId == c.id).length} көлік'),
                              onTap: isAdmin ? () => _edit(c) : null,
                              trailing: isAdmin
                                  ? IconButton(
                                      tooltip: 'Өшіру',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => _delete(c))
                                  : null,
                            ),
                          ),
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('Тарифті өзгерту бұрынғы брондардың сомасына әсер етпейді: '
                              'әр бронь өз тарифін сақтайды.'),
                        ),
                      ],
                    ),
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  final Category? category;

  const _CategoryDialog({this.category});

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.category?.name);
  late final _rate = TextEditingController(text: widget.category?.dailyRate.toString());
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _rate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final api = SessionScope.read(context).api!;
    final name = _name.text.trim();
    final rate = int.parse(_rate.text.trim());
    try {
      if (widget.category == null) {
        await api.createCategory(name, rate);
      } else {
        await api.updateCategory(widget.category!.id, name, rate);
      }
      if (!mounted) return;
      notify(context, 'Санат сақталды');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.status == 409 ? 'Бұл атау бұрыннан бар' : e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.category == null ? 'Жаңа санат' : 'Санатты өңдеу'),
        content: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              key: const Key('category_name'),
              controller: _name,
              decoration: const InputDecoration(labelText: 'Атауы*', hintText: 'Премиум'),
              validator: (v) => Validators.required(v, 'Атауы') ?? Validators.maxLength(v, 100),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('category_rate'),
              controller: _rate,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Тәуліктік тариф, ₸*', hintText: '25000'),
              validator: (v) => Validators.positiveInt(v, 'Тариф') ?? Validators.maxValue(v, 10000000),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Болдырмау')),
          FilledButton(onPressed: _saving ? null : _save, child: const Text('Сақтау')),
        ],
      );
}
