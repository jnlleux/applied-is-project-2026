import 'package:material_ui/material_ui.dart';

import '../logic/strings.dart';
import '../main.dart';

/// Text in the language chosen in the profile (Kazakh is the source language).
String tr(BuildContext context, String kk) => translate(SettingsScope.of(context).language, kk);

bool isRussian(BuildContext context) => SettingsScope.of(context).language == 'ru';
