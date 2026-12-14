import 'package:firebase_auth/firebase_auth.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<UserCredential> register(String email, String password) {
    return _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> login(String email, String password) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> logout() => _auth.signOut();

  /// 把 Firebase 错误码翻译成中文提示
  static String friendlyError(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'email-already-in-use':
          return '这个邮箱已经注册过了，请直接登录';
        case 'invalid-email':
          return '邮箱格式不对';
        case 'weak-password':
          return '密码太弱，至少要 6 位';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return '邮箱或密码不对';
        case 'user-disabled':
          return '这个账号已被停用';
        case 'too-many-requests':
          return '尝试太多次，请等一下再试';
        case 'network-request-failed':
          return '网络连不上，请检查网络';
        default:
          return '操作失败，请稍后再试';
      }
    }
    return '操作失败，请检查网络后再试';
  }
}
