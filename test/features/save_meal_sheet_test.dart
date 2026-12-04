import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:overload/core/database/app_database.dart';
import 'package:overload/core/di/injector.dart';
import 'package:overload/core/theme/app_theme.dart';
import 'package:overload/data/food_catalog.dart';
import 'package:overload/data/food_repository.dart';
import 'package:overload/features/food/food_sheets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late FoodRepository repo;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
    await sl.reset();
    await configureDependencies(database: AppDatabase(NativeDatabase.memory()));
    repo = sl<FoodRepository>();
  });

  tearDown(() async {
    await sl<AppDatabase>().close();
    await sl.reset();
  });

  testWidgets('Save as meal saves the picked entries', (tester) async {
    final day = DateTime(2026, 12, 4);
    await tester.runAsync(() async {
      await repo.logFood(foodCatalog.first, 150, day);
      await repo.logFood(foodCatalog[5], 80, day);
    });
    final entries = await tester.runAsync(() => repo.watchDay(day).first);
    String? saved;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => saved = await SaveMealSheet.show(context, entries!),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Save as a meal'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Breakfast');
    await tester.pump();
    await tester.tap(find.text('Save meal'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    final meals = await tester.runAsync(() => repo.watchMeals().first);
    expect(meals!.single.name, 'Breakfast');
    expect(meals.single.items, hasLength(2));
    expect(find.text('Save as a meal'), findsNothing); // sheet closed
    expect(saved, 'Breakfast'); // the screen gets the name to confirm with
  });
}
