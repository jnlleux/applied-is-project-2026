import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import '../data/models.dart';
import '../logic/validators.dart';
import '../main.dart';
import 'common.dart';

/// Add/Edit screen (admin). Returns true to the caller when data was saved.
class CarFormScreen extends StatefulWidget {
  final Car? car;

  const CarFormScreen({super.key, this.car});

  @override
  State<CarFormScreen> createState() => _CarFormScreenState();
}

class _CarFormScreenState extends State<CarFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _brand = TextEditingController(text: widget.car?.brand);
  late final _model = TextEditingController(text: widget.car?.model);
  late final _plate = TextEditingController(text: widget.car?.plate);
  late int? _categoryId = widget.car?.categoryId;
  List<Category> _categories = [];
  bool _saving = false;

  bool get _editing => widget.car != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final list = await SessionScope.read(context).api!.categories();
        if (mounted) setState(() => _categories = list);
      } on ApiException catch (e) {
        if (mounted) notify(context, e.message, error: true);
      }
    });
  }

  @override
  void dispose() {
    _brand.dispose();
    _model.dispose();
    _plate.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      notify(context, 'Өрістерді тексеріңіз', error: true);
      return;
    }
    setState(() => _saving = true);
    final data = {
      'brand': _brand.text.trim(),
      'model': _model.text.trim(),
      'plate': _plate.text.replaceAll(' ', '').toUpperCase(),
      'category_id': _categoryId,
    };
    final api = SessionScope.read(context).api!;
    try {
      _editing ? await api.updateCar(widget.car!.id, data) : await api.createCar(data);
      if (!mounted) return;
      notify(context, _editing ? 'Өзгерістер сақталды' : 'Көлік қосылды');
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      notify(context, e.status == 409 ? 'Бұл мемлекеттік нөмір бұрыннан бар' : e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Көлікті өңдеу' : 'Жаңа көлік')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            key: const Key('car_brand'),
            controller: _brand,
            decoration: const InputDecoration(labelText: 'Марка*', hintText: 'Toyota'),
            textCapitalization: TextCapitalization.words,
            validator: (v) => Validators.required(v, 'Марка') ?? Validators.maxLength(v, 100),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('car_model'),
            controller: _model,
            decoration: const InputDecoration(labelText: 'Модель*', hintText: 'Camry'),
            validator: (v) => Validators.required(v, 'Модель') ?? Validators.maxLength(v, 100),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('car_plate'),
            controller: _plate,
            decoration: const InputDecoration(labelText: 'Мемлекеттік нөмір*', hintText: '123ABC02'),
            textCapitalization: TextCapitalization.characters,
            validator: Validators.plate,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            // Re-created once categories arrive, so the saved category is pre-selected when editing.
            key: Key('car_category_${_categories.length}'),
            initialValue: _categories.any((c) => c.id == _categoryId) ? _categoryId : null,
            decoration: const InputDecoration(labelText: 'Санат (тариф)*'),
            items: [
              for (final c in _categories)
                DropdownMenuItem(value: c.id, child: Text('${c.name} — ${money(c.dailyRate)}/тәул.')),
            ],
            onChanged: (v) => setState(() => _categoryId = v),
            validator: (v) => v == null ? 'Санатты таңдаңыз' : null,
          ),
          const SizedBox(height: 8),
          Text('* міндетті өрістер', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('car_save'),
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.save),
            label: Text(_saving ? 'Сақталуда…' : 'Сақтау'),
          ),
        ]),
      ),
    );
  }
}
