import 'package:material_ui/material_ui.dart';

import '../../data/api_client.dart';
import '../../logic/validators.dart';
import '../../main.dart';
import '../common.dart';

/// Customer sign-up: creates a client record and a "client" account.
class RegisterScreen extends StatefulWidget {
  final String server;

  const RegisterScreen({super.key, required this.server});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _license = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  late final _server = TextEditingController(text: widget.server);
  bool _hidden = true;
  bool _agree = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _license, _username, _password, _repeat, _server]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (!_agree) {
      setState(() => _error = 'Деректерді өңдеуге келісім беріңіз');
      return;
    }
    setState(() => _busy = true);
    final session = SessionScope.read(context);
    try {
      await session.register(_server.text, _username.text, _password.text, _name.text, _license.text.toUpperCase());
      if (!mounted) return;
      notify(context, 'Тіркелу сәтті өтті!');
      Navigator.popUntil(context, (r) => r.isFirst); // root now shows the customer interface
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final eye = IconButton(
      icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
      onPressed: () => setState(() => _hidden = !_hidden),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Тіркелу')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Көлікті жалға алу үшін аккаунт ашыңыз', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('reg_name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Аты-жөні*', prefixIcon: Icon(Icons.person_outline)),
            validator: Validators.fullName,
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('reg_license'),
            controller: _license,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
                labelText: 'Жүргізуші куәлігі*', hintText: 'AB123456', prefixIcon: Icon(Icons.badge_outlined)),
            validator: Validators.license,
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('reg_username'),
            controller: _username,
            decoration: const InputDecoration(
                labelText: 'Логин*', hintText: 'aru_n', prefixIcon: Icon(Icons.alternate_email)),
            validator: Validators.username,
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('reg_password'),
            controller: _password,
            obscureText: _hidden,
            decoration: InputDecoration(
              labelText: 'Құпия сөз*',
              helperText: 'Кемінде 12 таңба, әріп пен сан',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: eye,
            ),
            validator: Validators.password,
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('reg_repeat'),
            controller: _repeat,
            obscureText: _hidden,
            decoration: const InputDecoration(labelText: 'Құпия сөзді қайталаңыз*', prefixIcon: Icon(Icons.lock_reset)),
            validator: (v) => v != _password.text ? 'Құпия сөздер сәйкес емес' : null,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _server,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(labelText: 'Сервер (API)', prefixIcon: Icon(Icons.dns_outlined)),
            validator: Validators.url,
          ),
          CheckboxListTile(
            key: const Key('reg_agree'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _agree,
            onChanged: (v) => setState(() => _agree = v ?? false),
            title: const Text('Аты-жөнім мен куәлік нөмірім брондау үшін сақталуына келісемін'),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, key: const Key('reg_error'), style: TextStyle(color: scheme.error)),
            ),
          FilledButton(
            key: const Key('reg_submit'),
            onPressed: _busy ? null : _submit,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Тіркелу'),
          ),
        ]),
      ),
    );
  }
}
