// Browser smoke test for the web database, run headless:
//   flutter build web --profile -t lib/main_selftest.dart -o build/web_selftest
// then open it in a real browser. The result is written to the page title
// ("SELFTEST OK …" / "SELFTEST FAIL …") so a headless run can read it.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/database/app_database.dart';
import 'data/backup_service.dart';
import 'data/program_setup.dart';
import 'data/training_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String result;
  try {
    final db = AppDatabase();
    final backup = BackupService(db);
    await backup.wipe();
    final repo = TrainingRepository(db);
    await ProgramSetup(db, repo).seedSampleData();
    final sessions = (await repo.watchHistory().first).length;
    final days = (await repo.watchDays().first).length;
    final perf = await repo.watchPerformances().first;
    final json = await backup.export();
    await backup.wipe();
    await backup.import(json);
    final restored = (await repo.watchHistory().first).length;
    result = 'SELFTEST OK sessions=$sessions days=$days '
        'exercises=${perf.length} restored=$restored';
    await backup.wipe();
  } catch (e, st) {
    result = 'SELFTEST FAIL $e ${st.toString().split('\n').take(3).join(' | ')}';
  }
  await SystemChrome.setApplicationSwitcherDescription(
    ApplicationSwitcherDescription(label: result),
  );
  runApp(Directionality(textDirection: TextDirection.ltr, child: Text(result)));
}
