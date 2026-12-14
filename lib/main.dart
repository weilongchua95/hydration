import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/app_state.dart';
import 'services/error_log_service.dart';
import 'widgets/update_dialog.dart';
import 'screens/auth_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/settings_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var firebaseReady = true;
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // 还没放 google-services.json 时会走到这里，显示配置提示页而不是闪退
    firebaseReady = false;
  }
  // 崩溃/错误监测：Crashlytics 上报 + 本地错误日志
  ErrorLogService.init(firebaseReady: firebaseReady);
  runApp(HydrationApp(firebaseReady: firebaseReady));
}

class HydrationApp extends StatefulWidget {
  final bool firebaseReady;

  const HydrationApp({super.key, required this.firebaseReady});

  @override
  State<HydrationApp> createState() => _HydrationAppState();
}

class _HydrationAppState extends State<HydrationApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    // 每次启动检查 GitHub Releases 最新版本，有新版才弹窗，
    // 没网/没配置仓库时静默，不打扰用户。
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ctx = _navigatorKey.currentContext;
      if (ctx != null) await checkUpdateOnStartup(ctx);
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Hydration',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B84D8)),
        scaffoldBackgroundColor: const Color(0xFFEAF4FB),
        useMaterial3: true,
      ),
      home: widget.firebaseReady
          ? ChangeNotifierProvider(
              create: (_) => AppState(),
              child: const RootScreen(),
            )
          : const FirebaseSetupScreen(),
    );
  }
}

class RootScreen extends StatelessWidget {
  const RootScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.user == null) {
      return const AuthScreen();
    }
    return const MainShell();
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  late final _pages = [
    HomeScreen(onOpenSettings: () => setState(() => _index = 2)),
    const HistoryScreen(),
    const SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.local_drink_outlined),
            selectedIcon: Icon(Icons.local_drink),
            label: '喝水',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: '历史',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}

/// 还没配置 Firebase 时的提示页
class FirebaseSetupScreen extends StatelessWidget {
  const FirebaseSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Image.asset('assets/glass_man.png', height: 220),
              const SizedBox(height: 20),
              const Text(
                '还差一步：未配置 Firebase',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              const Text(
                '这个 APP 需要连接你自己的 Firebase 项目才能注册登录和同步数据。'
                '请按项目 README 的步骤，在 Firebase 控制台下载 google-services.json，'
                '放进 android/app/ 后重新编译安装。',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
