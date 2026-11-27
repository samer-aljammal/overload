import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/database/app_database.dart';
import '../domain/models.dart';

class BodyRepository {
  BodyRepository(AppDatabase db) : _db = db;

  final AppDatabase _db;

  Stream<List<BodyweightEntry>> watchEntries() {
    final q = _db.select(_db.bodyweightEntries)
      ..orderBy([(b) => OrderingTerm.asc(b.date)]);
    return q.watch().map(
      (rows) => rows
          .map((r) => BodyweightEntry(id: r.id, date: r.date, weight: r.weight))
          .toList(),
    );
  }

  /// One weigh-in per calendar day: logging again the same day replaces
  /// the earlier number instead of adding a second point to the chart.
  Future<void> log(DateTime date, double weight) => _db.transaction(() async {
    final day = DateTime(date.year, date.month, date.day);
    final next = day.add(const Duration(days: 1));
    await (_db.delete(_db.bodyweightEntries)..where(
          (b) =>
              b.date.isBiggerOrEqualValue(day) & b.date.isSmallerThanValue(next),
        ))
        .go();
    await _db
        .into(_db.bodyweightEntries)
        .insert(
          BodyweightEntriesCompanion.insert(
            id: const Uuid().v4(),
            date: date,
            weight: weight,
          ),
        );
  });

  Future<void> delete(String id) =>
      (_db.delete(_db.bodyweightEntries)..where((b) => b.id.equals(id))).go();
}
