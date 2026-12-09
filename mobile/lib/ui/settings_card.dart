import 'package:material_ui/material_ui.dart';

import '../main.dart';
import 'tr.dart';

/// Night theme and interface language; saved on the device.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = SettingsScope.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Column(children: [
        SwitchListTile(
          key: const Key('dark_switch'),
          secondary: const Icon(Icons.dark_mode_outlined),
          title: Text(tr(context, 'Түнгі тақырып')),
          value: settings.dark,
          onChanged: settings.setDark,
        ),
        ListTile(
          leading: const Icon(Icons.translate),
          title: Text(tr(context, 'Тіл')),
          trailing: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'kk', label: Text('ҚАЗ', key: Key('lang_kk'))),
              ButtonSegment(value: 'ru', label: Text('РУС', key: Key('lang_ru'))),
            ],
            selected: {settings.language},
            onSelectionChanged: (v) => settings.setLanguage(v.first),
          ),
        ),
      ]),
    );
  }
}
