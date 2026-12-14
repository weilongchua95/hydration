import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/day_record.dart';
import '../models/user_profile.dart';

/// 所有数据按 UID 隔离：
/// users/{uid}                 个人资料
/// users/{uid}/days/{yyyy-MM-dd}  每日喝水记录
/// 安全规则见项目根目录 firestore.rules，只有本人能读写。
class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection('users').doc(uid);

  CollectionReference<Map<String, dynamic>> _daysCol(String uid) =>
      _userDoc(uid).collection('days');

  Stream<UserProfile?> watchProfile(String uid) {
    return _userDoc(uid).snapshots().map((snap) {
      final data = snap.data();
      if (data == null) return null;
      return UserProfile.fromMap(uid, data);
    });
  }

  Future<void> saveProfile(UserProfile profile) {
    return _userDoc(profile.uid).set(profile.toMap(), SetOptions(merge: true));
  }

  Stream<DayRecord?> watchDay(String uid, String dateKey) {
    return _daysCol(uid).doc(dateKey).snapshots().map((snap) {
      final data = snap.data();
      if (data == null) return null;
      return DayRecord.fromMap(dateKey, data);
    });
  }

  Future<void> saveDay(String uid, DayRecord record) {
    return _daysCol(uid).doc(record.dateKey).set(record.toMap());
  }

  /// 最近 [days] 天的历史记录（包含今天），按日期从新到旧。
  /// 不用 orderBy 查询（避免 Firestore 要求建 composite index 报错），
  /// 文档 ID 本身就是日期，直接读全部后在客户端排序。
  Stream<List<DayRecord>> watchRecentDays(String uid, {int days = 30}) {
    return _daysCol(uid).snapshots().map((snap) {
      final records = snap.docs
          .map((doc) => DayRecord.fromMap(doc.id, doc.data()))
          .toList()
        ..sort((a, b) => b.dateKey.compareTo(a.dateKey));
      return records.take(days).toList();
    });
  }
}
