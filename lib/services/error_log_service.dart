
import 'dart:async';
import 'dart:ui';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 错误监测：Firebase Crashlytics 云端上报 + 本地错误日志。
///
/// - Firebase 已配置时，崩溃和错误自动上报到 Crashlytics（需先在
///   Firebase 控制台启用 Crashlytics，见 README）。
/// - 同时把最近 100 条错误存在手机本地，设置页「错误日志」可查看和复制，
///   没网、没配置 Firebase 时也能排查。
/// - 本地日志只是排障缓存，不含饮水数据；饮水数据只在 Firestore 云端，
///   更新覆盖安装不会删除。
class ErrorLogService {
  static const _key = 'local_error_log_v1';
  static const _maxEntries = 100;
  static bool _firebaseReady = false;

  /// 在 main() 里 Firebase 初始化后调用一次。
  static void init({required bool firebaseReady}) {
    _firebaseReady = firebaseReady;
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      record(details.exception, details.stack, context: 'FlutterError');
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, context: 'PlatformDispatcher');
      return true;
    };
  }

  static Future<void> record(Object error, StackTrace? stack,
      {String context = ''}) async {
    final entry =
        '${DateTime.now().toIso8601String()} [$context] $error\n${stack ?? ''}';
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_key) ?? <String>[];
      list.insert(0, entry);
      if (list.length > _maxEntries) {
        list.removeRange(_maxEntries, list.length);
      }
      await prefs.setStringList(_key, list);
    } catch (_) {
      // 本地日志写失败不能再引发崩溃
    }
    if (_firebaseReady) {
      try {
        await FirebaseCrashlytics.instance.recordError(
          error,
          stack,
          reason: context.isEmpty ? null : context,
          fatal: false,
        );
      } catch (_) {
        // Crashlytics 未启用时静默，本地日志已有记录
      }
    }
  }

  static Future<List<String>> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key) ?? <String>[];
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
