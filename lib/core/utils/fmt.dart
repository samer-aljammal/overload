import 'package:intl/intl.dart';

import '../../domain/progression.dart';

/// Every number and date the app shows goes through here, so "82.5 kg"
/// looks the same on every screen.
abstract final class Fmt {
  static final _thousands = NumberFormat.decimalPattern('en');

  /// 82.5 → "82.5", 80.0 → "80", 1.25 → "1.25".
  static String weight(double kg) {
    if (kg == kg.roundToDouble()) return kg.toStringAsFixed(0);
    final s = kg.toStringAsFixed(2);
    return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  }

  static String kg(double kg) => '${weight(kg)} kg';

  /// "80 × 8", or "BW × 12" for bodyweight work.
  static String set(SetRecord s) =>
      '${s.weight > 0 ? weight(s.weight) : 'BW'} × ${s.reps}';

  /// Compact list of sets: "80×8 · 80×8 · 77.5×7".
  static String sets(List<SetRecord> sets) => sets
      .map((s) => '${s.weight > 0 ? weight(s.weight) : 'BW'}×${s.reps}')
      .join('  ·  ');

  /// Tonnage: "8,420 kg" below ten tonnes, "12.4 t" above.
  static String volume(double kg) {
    if (kg >= 10000) return '${(kg / 1000).toStringAsFixed(1)} t';
    return '${_thousands.format(kg.round())} kg';
  }

  /// "1,840" — calories are whole numbers with thousands separators.
  static String kcal(double v) => _thousands.format(v.round());

  /// "+8.2 %", "−1.4 %", "0 %". Uses a real minus sign.
  static String percent(double change) {
    final p = change * 100;
    if (p.abs() < 0.05) return '0 %';
    final sign = p > 0 ? '+' : '−';
    return '$sign${p.abs().toStringAsFixed(p.abs() >= 10 ? 0 : 1)} %';
  }

  static String duration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h == 0) return '$m min';
    return '$h h ${m.toString().padLeft(2, '0')} min';
  }

  /// Timer style "47:05" / "1:02:10".
  static String clock(Duration d) {
    final h = d.inHours;
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  /// "Today", "Yesterday", "Tue", "Tue 24 Nov", "24 Nov 2025".
  static String day(DateTime date, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final d = _dateOnly(date);
    final diff = today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff > 1 && diff < 7) return DateFormat('EEEE', 'en').format(date);
    if (d.year == today.year) return DateFormat('EEE d MMM', 'en').format(date);
    return DateFormat('d MMM y', 'en').format(date);
  }

  /// "3 days ago" style, for "last time" lines.
  static String ago(DateTime date, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final diff = today.difference(_dateOnly(date)).inDays;
    if (diff <= 0) return 'today';
    if (diff == 1) return 'yesterday';
    if (diff < 14) return '$diff days ago';
    if (diff < 60) return '${(diff / 7).floor()} weeks ago';
    return DateFormat('d MMM', 'en').format(date);
  }

  static String shortDate(DateTime d) => DateFormat('d MMM', 'en').format(d);

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
}
