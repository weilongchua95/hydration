import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 喝水提醒设置 + 本地通知调度（原生 AlarmManager，不依赖第三方插件）。
class ReminderSettings {
  final bool enabled;
  final int intervalMinutes; // 30 / 45 / 60
  final bool sound;

  const ReminderSettings({
    this.enabled = true,
    this.intervalMinutes = 45,
    this.sound = true,
  });

  ReminderSettings copyWith({bool? enabled, int? intervalMinutes, bool? sound}) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      sound: sound ?? this.sound,
    );
  }
}

class ReminderService {
  static const _channel = MethodChannel('com.chua.hydration/reminder');

  static Future<ReminderSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ReminderSettings(
      enabled: prefs.getBool('reminder_enabled') ?? true,
      intervalMinutes: prefs.getInt('reminder_interval') ?? 45,
      sound: prefs.getBool('reminder_sound') ?? true,
    );
  }

  static Future<void> save(ReminderSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reminder_enabled', settings.enabled);
    await prefs.setInt('reminder_interval', settings.intervalMinutes);
    await prefs.setBool('reminder_sound', settings.sound);
  }

  /// 请求通知权限（Android 13+），返回是否已允许
  static Future<bool> requestPermission() async {
    try {
      final ok = await _channel.invokeMethod<bool>('requestPermission');
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 在 [at] 时间弹一条喝水提醒通知；同一时间只保留一条，新的覆盖旧的。
  static Future<void> schedule({
    required DateTime at,
    required String title,
    required String body,
    required bool sound,
  }) async {
    try {
      await _channel.invokeMethod('schedule', {
        'triggerAtMs': at.millisecondsSinceEpoch,
        'title': title,
        'body': body,
        'sound': sound,
      });
    } catch (_) {
      // 通知调度失败不影响喝水记录本身
    }
  }

  static Future<void> cancel() async {
    try {
      await _channel.invokeMethod('cancel');
    } catch (_) {}
  }
}
