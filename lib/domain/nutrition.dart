import 'package:equatable/equatable.dart';

/// Energy and macronutrients. Used both "per 100 g" (a food) and as an
/// absolute amount (a logged portion, a day's total).
class Macros extends Equatable {
  const Macros({
    required this.kcal,
    required this.protein,
    required this.carbs,
    required this.fat,
  });

  static const zero = Macros(kcal: 0, protein: 0, carbs: 0, fat: 0);

  final double kcal;
  final double protein;
  final double carbs;
  final double fat;

  /// The amount in [grams] of a food whose values are per 100 g.
  Macros forGrams(double grams) => this * (grams / 100);

  Macros operator *(double f) => Macros(
    kcal: kcal * f,
    protein: protein * f,
    carbs: carbs * f,
    fat: fat * f,
  );

  Macros operator +(Macros o) => Macros(
    kcal: kcal + o.kcal,
    protein: protein + o.protein,
    carbs: carbs + o.carbs,
    fat: fat + o.fat,
  );

  static Macros sum(Iterable<Macros> all) => all.fold(zero, (a, b) => a + b);

  @override
  List<Object?> get props => [kcal, protein, carbs, fat];
}

/// A food you can log: built in, created by you, or estimated by AI.
class Food extends Equatable {
  const Food({
    required this.ref,
    required this.name,
    required this.per100g,
    this.servingGrams,
    this.servingName,
    this.estimate = false,
    this.custom = false,
  });

  /// Stable reference: `b:<key>` for built-in foods, `c:<id>` for yours.
  final String ref;
  final String name;
  final Macros per100g;

  /// A natural portion, e.g. 50 g = "egg", 30 g = "scoop".
  final double? servingGrams;
  final String? servingName;

  /// Values are a typical-recipe estimate (home-cooked dishes), not a
  /// measured reference.
  final bool estimate;
  final bool custom;

  /// A sensible starting amount when the portion editor opens.
  double get defaultGrams => servingGrams ?? 100;

  @override
  List<Object?> get props => [ref, name, per100g, servingGrams, servingName];
}

/// Searching foods by what people actually type: "chick", "rice", "eggs".
abstract final class FoodSearch {
  /// Foods matching [query], best first: name starts with the query, then
  /// a word starts with it, then it appears anywhere. Every word of the
  /// query must match ("chicken cooked" finds "Chicken breast, cooked").
  static List<Food> search(Iterable<Food> foods, String query, {int limit = 40}) {
    final words = _words(query);
    if (words.isEmpty) return const [];
    final scored = <(int, Food)>[];
    for (final f in foods) {
      final name = f.name.toLowerCase();
      final nameWords = _words(name);
      var score = 0;
      var all = true;
      for (final w in words) {
        if (name.startsWith(w)) {
          score += 3;
        } else if (nameWords.any((n) => n.startsWith(w))) {
          score += 2;
        } else if (name.contains(w)) {
          score += 1;
        } else {
          all = false;
          break;
        }
      }
      if (!all) continue;
      // Your own foods first among equals: you made them for a reason.
      if (f.custom) score += 1;
      scored.add((score, f));
    }
    scored.sort((a, b) {
      final s = b.$1.compareTo(a.$1);
      return s != 0 ? s : a.$2.name.length.compareTo(b.$2.name.length);
    });
    return scored.take(limit).map((e) => e.$2).toList();
  }

  static List<String> _words(String s) => s
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9؀-ۿ]+'))
      .where((w) => w.isNotEmpty)
      .toList();
}

/// Suggested daily protein from bodyweight: 1.8 g per kg is the middle of
/// the 1.6–2.2 g/kg range sports-nutrition research supports for people
/// lifting to build muscle.
int suggestedProtein(double bodyweightKg) => (bodyweightKg * 1.8).round();
