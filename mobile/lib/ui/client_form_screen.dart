import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'common.dart';

/// Add/Edit client (admin). Pops `true`, or the created [Client] when
/// [returnCreated] is set (used from the booking screen).
class ClientFormScreen extends StatefulWidget {
  final Client? client;
  final bool returnCreated;

  const ClientFormScreen({super.key, this.client, this.returnCreated = false});

  @override
  State<ClientFormScreen> createState() => _ClientFormScreenState();
}

class _ClientFormScreenState extends State<ClientFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.client?.fullName);
  late final _license = TextEditingController(text: widget.client?.licenseNumber);
  bool _saving = false;

  bool get _editing => widget.client != null;

  @override
  void dispose() {
    _name.dispose();
    _license.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      notify(context, 'Өрістерді тексеріңіз', error: true);
      return;
    }
    setState(() => _saving = true);
    final api = SessionScope.read(context).api!;
    final name = _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    final license = _license.text.trim().toUpperCase();
    try {
      final saved = _editing
          ? await api.updateClient(widget.client!.id, name, license)
          : await api.createClient(name, license);
      if (!mounted) return;
      notify(context, _editing ? 'Клиент жаңартылды' : 'Клиент қосылды');
      if (widget.returnCreated) {
        Navigator.pop(context, saved);
      } else {
        Navigator.pop(context, true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Бұл куәлік нөмірі бұрыннан бар' : e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_editing ? 'Клиентті өңдеу' : 'Жаңа клиент')),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(
              key: const Key('client_name'),
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Аты-жөні*', hintText: 'Асанов Ерлан', prefixIcon: Icon(Icons.person_outline)),
              validator: Validators.fullName,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('client_license'),
              controller: _license,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                  labelText: 'Жүргізуші куәлігінің нөмірі*', hintText: 'AB123456', prefixIcon: Icon(Icons.badge_outlined)),
              validator: Validators.license,
            ),
            const SizedBox(height: 8),
            Text('* міндетті өрістер. Куәлік нөмірі қайталанбауы керек.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 24),
            FilledButton.icon(
              key: const Key('client_save'),
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              icon: const Icon(Icons.save),
              label: Text(_saving ? 'Сақталуда…' : 'Сақтау'),
            ),
          ]),
        ),
      );
}
