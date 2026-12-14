class DrinkEntry {
  final int amountMl;
  final DateTime time;

  const DrinkEntry({required this.amountMl, required this.time});

  factory DrinkEntry.fromMap(Map<String, dynamic> map) {
    return DrinkEntry(
      amountMl: (map['amountMl'] ?? 0) as int,
      time: DateTime.fromMillisecondsSinceEpoch((map['timeMs'] ?? 0) as int),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'amountMl': amountMl,
      'timeMs': time.millisecondsSinceEpoch,
    };
  }
}

/// 一天的喝水记录，文档 ID 是本地日期 yyyy-MM-dd
class DayRecord {
  final String dateKey;
  final int goalMl;
  final List<DrinkEntry> entries;

  const DayRecord({
    required this.dateKey,
    required this.goalMl,
    required this.entries,
  });

  int get totalMl => entries.fold(0, (sum, e) => sum + e.amountMl);

  double get percent => goalMl <= 0 ? 0 : (totalMl / goalMl).clamp(0.0, 1.0);

  bool get goalReached => totalMl >= goalMl;

  factory DayRecord.fromMap(String dateKey, Map<String, dynamic> map) {
    final raw = (map['entries'] as List<dynamic>? ?? []);
    return DayRecord(
      dateKey: dateKey,
      goalMl: (map['goalMl'] ?? 2000) as int,
      entries: raw
          .map((e) => DrinkEntry.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'goalMl': goalMl,
      'totalMl': totalMl,
      'entries': entries.map((e) => e.toMap()).toList(),
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    };
  }
}

/// 本地日期键 yyyy-MM-dd
String dateKeyOf(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}
