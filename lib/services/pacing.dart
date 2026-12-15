import 'dart:math' as math;

import '../models/day_record.dart';

/// 喝水节奏计算结果
class PacingPlan {
  /// 距离目标还差多少 ml
  final int remainingMl;

  /// 下一杯建议喝多少 ml（小口，100~250，不硬灌）
  final int suggestedMl;

  /// 下次喝水时间
  final DateTime nextDrinkAt;

  /// 最近 60 分钟累计喝了多少 ml
  final int lastHourMl;

  /// 最近 30 分钟累计喝了多少 ml
  final int last30MinMl;

  /// 是否已达标
  final bool goalDone;

  const PacingPlan({
    required this.remainingMl,
    required this.suggestedMl,
    required this.nextDrinkAt,
    required this.lastHourMl,
    required this.last30MinMl,
    required this.goalDone,
  });

  /// 喝太快提醒：30 分钟超过 300ml，或 1 小时超过 500ml
  bool get tooFast => last30MinMl > 300 || lastHourMl > 500;

  /// 红色警告：1 小时超过 1000ml，容易尿频
  bool get dangerFast => lastHourMl > 1000;
}

/// 清醒时段：早上 7:00 到晚上 10:00，目标在这段时间内喝完。
const int kWakeStartHour = 7;
const int kWakeEndHour = 22;

/// 单次建议量上限（小口慢饮，防尿频）
const int kMaxSipMl = 250;
const int kMinSipMl = 100;

/// 按目标、已喝、提醒间隔算节奏。
/// 错过没喝时不用手动改：剩余量不变、剩余时间变少，
/// 下一杯建议量会自动适度加大（封顶 250ml），补不完就顺延到后面几杯。
PacingPlan computePacing({
  required int goalMl,
  required List<DrinkEntry> entries,
  required int intervalMinutes,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final total = entries.fold(0, (sum, e) => sum + e.amountMl);
  final remaining = math.max(0, goalMl - total);
  final lastHour = entries
      .where((e) => current.difference(e.time).inMinutes < 60)
      .fold(0, (sum, e) => sum + e.amountMl);
  final last30Min = entries
      .where((e) => current.difference(e.time).inMinutes < 30)
      .fold(0, (sum, e) => sum + e.amountMl);

  if (remaining <= 0) {
    return PacingPlan(
      remainingMl: 0,
      suggestedMl: 0,
      nextDrinkAt: current,
      lastHourMl: lastHour,
      last30MinMl: last30Min,
      goalDone: true,
    );
  }

  // 今天清醒时段结束时间；过了就顺延到明天早上开始算
  var dayEnd = DateTime(current.year, current.month, current.day, kWakeEndHour);
  var windowStart = current;
  if (!current.isBefore(dayEnd)) {
    final tomorrow = current.add(const Duration(days: 1));
    windowStart =
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, kWakeStartHour);
    dayEnd = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, kWakeEndHour);
  } else if (current.hour < kWakeStartHour) {
    windowStart =
        DateTime(current.year, current.month, current.day, kWakeStartHour);
  }

  final minutesLeft = math.max(intervalMinutes, dayEnd.difference(windowStart).inMinutes);
  final slots = math.max(1, (minutesLeft / intervalMinutes).ceil());
  var suggested = (remaining / slots / 10).ceil() * 10;
  suggested = suggested.clamp(kMinSipMl, kMaxSipMl);
  if (suggested > remaining) suggested = remaining;

  // 下次喝水时间：上一杯 + 间隔；没喝过就从现在起算一个间隔
  DateTime next;
  if (entries.isEmpty) {
    next = windowStart.isAfter(current)
        ? windowStart
        : current.add(Duration(minutes: intervalMinutes));
  } else {
    final last = entries
        .map((e) => e.time)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    next = last.add(Duration(minutes: intervalMinutes));
    if (next.isBefore(current)) next = current; // 已到期，马上提醒
  }

  return PacingPlan(
    remainingMl: remaining,
    suggestedMl: suggested,
    nextDrinkAt: next,
    lastHourMl: lastHour,
    last30MinMl: last30Min,
    goalDone: false,
  );
}
