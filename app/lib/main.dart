import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kolbi_ui/kolbi_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/config/app_settings.dart';
import 'shell/routine_feed.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerKolbiFontLicenses();
  final (prefs, _) = await (SharedPreferences.getInstance(), initializeDateFormatting('ko')).wait;

  // A container of our own, so the routine start below can use it outside the widget tree (SPEC-ROUTINE-001).
  final container = ProviderContainer(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const CallMateApp(),
    ),
  );
  // After the first frame, so a reminder that launched the app can navigate.
  WidgetsBinding.instance.addPostFrameCallback((_) => startRoutines(container));
}
