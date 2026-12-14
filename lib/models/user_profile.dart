/// 身份标签选项
const List<String> kIdentityLabels = ['自己', '女朋友', '男朋友', '朋友', '家人'];

class UserProfile {
  final String uid;
  final String email;
  final String nickname;
  final String identityLabel;
  final int dailyGoalMl;
  final String? avatarBase64; // 本地图片转 base64，存在 Firestore
  final String? glassImageBase64; // 用户上传照片生成的玻璃人图（带 alpha 轮廓 PNG base64）

  const UserProfile({
    required this.uid,
    required this.email,
    required this.nickname,
    required this.identityLabel,
    this.dailyGoalMl = 2000,
    this.avatarBase64,
    this.glassImageBase64,
  });

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    return UserProfile(
      uid: uid,
      email: (map['email'] ?? '') as String,
      nickname: (map['nickname'] ?? '') as String,
      identityLabel: (map['identityLabel'] ?? '自己') as String,
      dailyGoalMl: (map['dailyGoalMl'] ?? 2000) as int,
      avatarBase64: map['avatarBase64'] as String?,
      glassImageBase64: map['glassImageBase64'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'nickname': nickname,
      'identityLabel': identityLabel,
      'dailyGoalMl': dailyGoalMl,
      'avatarBase64': avatarBase64,
      'glassImageBase64': glassImageBase64,
    };
  }

  UserProfile copyWith({
    String? nickname,
    String? identityLabel,
    int? dailyGoalMl,
    String? avatarBase64,
    bool clearAvatar = false,
    String? glassImageBase64,
    bool clearGlass = false,
  }) {
    return UserProfile(
      uid: uid,
      email: email,
      nickname: nickname ?? this.nickname,
      identityLabel: identityLabel ?? this.identityLabel,
      dailyGoalMl: dailyGoalMl ?? this.dailyGoalMl,
      avatarBase64: clearAvatar ? null : (avatarBase64 ?? this.avatarBase64),
      glassImageBase64:
          clearGlass ? null : (glassImageBase64 ?? this.glassImageBase64),
    );
  }
}
