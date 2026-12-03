import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/backup_service.dart';
import '../../data/body_repository.dart';
import '../../data/food_repository.dart';
import '../../data/photo_estimator.dart';
import '../config.dart';
import '../../data/program_setup.dart';
import '../../data/settings_repository.dart';
import '../../data/training_repository.dart';
import '../database/app_database.dart';

final sl = GetIt.instance;

Future<void> configureDependencies({AppDatabase? database}) async {
  final prefs = await SharedPreferences.getInstance();
  final db = database ?? AppDatabase();
  sl
    ..registerSingleton<AppDatabase>(db)
    ..registerSingleton(SettingsRepository(prefs))
    ..registerSingleton(TrainingRepository(db))
    ..registerSingleton(BodyRepository(db))
    ..registerSingleton(FoodRepository(db))
    ..registerSingleton(PhotoEstimator(endpoint: photoEndpoint))
    ..registerSingleton(BackupService(db))
    ..registerSingleton(ProgramSetup(db, sl<TrainingRepository>()));
}
