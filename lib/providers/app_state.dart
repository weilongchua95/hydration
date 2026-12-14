import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/day_record.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/pacing.dart';
import '../services/reminder_service.dart';

class AppState extends ChangeNotifier {
  AppState() {
    ReminderService.load().then((settings) {
      _reminderSettings = settings;
      notifyListeners();
      _rescheduleReminder();
    });
    _authSub = _auth.authStateChanges.listen(_onAuthChanged);
    // 每分钟检查一次日期，跨天自动切换到新一天的记录（进度归零）
    _dayTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      final key = dateKeyOf(DateTime.now());
      if (key != _todayKey) {
        _todayKey = key;
        _subscribeDay();
        notifyListeners();
      }
    });
  }

  final AuthService _auth = AuthService();
  final FirestoreService _firestore = FirestoreService();

  StreamSubscription<User?>? _authSub;
  StreamSubscription<UserProfile?>? _profileSub;
  StreamSubscription<DayRecord?>? _daySub;
  Timer? _dayTimer;

  User? _user;
  UserProfile? _profile;
  DayRecord? _today;
  String _todayKey = dateKeyOf(DateTime.now());
  bool _loading = true;
  ReminderSettings _reminderSettings = const ReminderSettings();

  User? get user => _user;
  UserProfile? get profile => _profile;
  bool get loading => _loading;
  String get todayKey => _todayKey;

  int get goalMl => _profile?.dailyGoalMl ?? 2000;
  int get todayTotalMl => _today?.totalMl ?? 0;
  double get todayPercent =>
      goalMl <= 0 ? 0 : (todayTotalMl / goalMl).clamp(0.0, 1.0);
  List<DrinkEntry> get todayEntries => _today?.entries ?? const [];
  ReminderSettings get reminderSettings => _reminderSettings;

  /// 当前喝水节奏计划（下次时间、建议量、最近1小时量）
  PacingPlan get pacing => computePacing(
        goalMl: goalMl,
        entries: todayEntries,
        intervalMinutes: _reminderSettings.intervalMinutes,
      );

  Future<void> updateReminderSettings(ReminderSettings settings) async {
    _reminderSettings = settings;
    notifyListeners();
    await ReminderService.save(settings);
    if (settings.enabled) {
      await ReminderService.requestPermission();
    }
    _rescheduleReminder();
  }

  /// 按当前节奏安排下一条提醒通知；达标或关闭提醒时取消。
  void _rescheduleReminder() {
    if (_user == null || !_reminderSettings.enabled) {
      ReminderService.cancel();
      return;
    }
    final plan = pacing;
    if (plan.goalDone) {
      ReminderService.cancel();
      return;
    }
    final at = plan.nextDrinkAt.isAfter(DateTime.now())
        ? plan.nextDrinkAt
        : DateTime.now().add(const Duration(minutes: 1));
    ReminderService.schedule(
      at: at,
      title: '该喝水了',
      body: '小口喝约 ${plan.suggestedMl} ml 就好，少量多次，'
          '今天还差 ${plan.remainingMl} ml。',
      sound: _reminderSettings.sound,
    );
  }

  void _onAuthChanged(User? user) {
    _user = user;
    _profileSub?.cancel();
    _daySub?.cancel();
    _profile = null;
    _today = null;
    if (user == null) {
      _loading = false;
      notifyListeners();
      return;
    }
    _loading = true;
    notifyListeners();
    _profileSub = _firestore.watchProfile(user.uid).listen((profile) {
      _profile = profile;
      _loading = false;
      notifyListeners();
      _rescheduleReminder();
    });
    _subscribeDay();
  }

  void _subscribeDay() {
    final uid = _user?.uid;
    _daySub?.cancel();
    if (uid == null) return;
    _daySub = _firestore.watchDay(uid, _todayKey).listen((record) {
      _today = record;
      notifyListeners();
      _rescheduleReminder();
    });
  }

  Future<void> register({
    required String email,
    required String password,
    required String nickname,
    required String identityLabel,
  }) async {
    final cred = await _auth.register(email, password);
    final uid = cred.user!.uid;
    await _firestore.saveProfile(UserProfile(
      uid: uid,
      email: email.trim(),
      nickname: nickname.trim(),
      identityLabel: identityLabel,
      dailyGoalMl: 2000,
    ));
  }

  Future<void> login(String email, String password) async {
    await _auth.login(email, password);
  }

  /// 退出登录只清本机状态，不删除云端数据
  Future<void> logout() async {
    await ReminderService.cancel();
    await _auth.logout();
  }

  Future<void> addDrink(int amountMl) async {
    final uid = _user?.uid;
    if (uid == null || amountMl <= 0) return;
    final entries = List<DrinkEntry>.from(todayEntries)
      ..add(DrinkEntry(amountMl: amountMl, time: DateTime.now()));
    final record = DayRecord(dateKey: _todayKey, goalMl: goalMl, entries: entries);
    _today = record; // 先本地更新，水位立刻动
    notifyListeners();
    _rescheduleReminder();
    await _firestore.saveDay(uid, record);
  }

  /// 删除今天的某一笔记录（index 按时间顺序）
  Future<void> deleteEntry(int index) async {
    final uid = _user?.uid;
    if (uid == null || index < 0 || index >= todayEntries.length) return;
    final entries = List<DrinkEntry>.from(todayEntries)..removeAt(index);
    final record = DayRecord(dateKey: _todayKey, goalMl: goalMl, entries: entries);
    _today = record;
    notifyListeners();
    _rescheduleReminder();
    await _firestore.saveDay(uid, record);
  }

  Future<void> undoLastDrink() async {
    final uid = _user?.uid;
    if (uid == null || todayEntries.isEmpty) return;
    final entries = List<DrinkEntry>.from(todayEntries)..removeLast();
    final record = DayRecord(dateKey: _todayKey, goalMl: goalMl, entries: entries);
    _today = record;
    notifyListeners();
    _rescheduleReminder();
    await _firestore.saveDay(uid, record);
  }

  Future<void> updateProfile(UserProfile profile) async {
    _profile = profile;
    notifyListeners();
    await _firestore.saveProfile(profile);
  }

  Stream<List<DayRecord>> watchHistory() {
    final uid = _user?.uid;
    if (uid == null) return const Stream.empty();
    return _firestore.watchRecentDays(uid);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    _daySub?.cancel();
    _dayTimer?.cancel();
    super.dispose();
  }
}
