import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'customer/register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _server = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreLastLogin());
  }

  /// Restores the last server and username saved with SharedPreferences.
  Future<void> _restoreLastLogin() async {
    final session = SessionScope.read(context); // read before the async gap
    final (server, username) = await session.lastLogin();
    if (!mounted) return;
    setState(() {
      _server.text = server;
      _username.text = username;
    });
  }

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await SessionScope.read(context).login(_server.text, _username.text, _password.text);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('АВТОПАРК • МОБИЛЬДІ ҚОСЫМША',
                        style: TextStyle(fontSize: 12, letterSpacing: 1, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    const AutoRentLogo(),
                    const SizedBox(height: 16),
                    Text('Көлігіңді таңда.',
                        style: Theme.of(context)
                            .textTheme
                            .displaySmall
                            ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.5, color: scheme.onSurface)),
                    const SizedBox(height: 8),
                    Text('Кіріп, көлікті брондаңыз немесе автопаркті басқарыңыз.',
                        style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5)),
                    const SizedBox(height: 32),
                    TextFormField(
                      key: const Key('login_username'),
                      controller: _username,
                      decoration: const InputDecoration(labelText: 'Логин', prefixIcon: Icon(Icons.person_outline)),
                      textInputAction: TextInputAction.next,
                      validator: (v) => Validators.required(v, 'Логин'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('login_password'),
                      controller: _password,
                      obscureText: _hidden,
                      decoration: InputDecoration(
                        labelText: 'Құпия сөз',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: _hidden ? 'Көрсету' : 'Жасыру',
                          icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => _hidden = !_hidden),
                        ),
                      ),
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) => Validators.required(v, 'Құпия сөз'),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const Key('login_server'),
                      controller: _server,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(labelText: 'Сервер (API)', prefixIcon: Icon(Icons.dns_outlined)),
                      validator: Validators.url,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(_error!, key: const Key('login_error'), style: TextStyle(color: scheme.error)),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('login_button'),
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      child: _busy
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Кіру'),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      key: const Key('open_register'),
                      onPressed: () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => RegisterScreen(server: _server.text))),
                      child: const Text('Клиентсіз бе? Тіркелу'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
