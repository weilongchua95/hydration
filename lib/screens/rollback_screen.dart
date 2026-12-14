
import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../widgets/update_dialog.dart';

/// 版本回退：列出 GitHub Releases 旧版本 APK 下载安装。
///
/// 注意：Android 不允许直接降级覆盖安装。回退要先卸载当前版本，
/// 再安装旧版 APK；饮水数据在 Firestore 云端，卸载不会删云端资料，
/// 重新登录同一账号记录就回来。
class RollbackScreen extends StatefulWidget {
  const RollbackScreen({super.key});

  @override
  State<RollbackScreen> createState() => _RollbackScreenState();
}

class _RollbackScreenState extends State<RollbackScreen> {
  List<ReleaseInfo> _releases = const [];
  String _current = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final current = await UpdateService.currentVersion();
    final releases = await UpdateService.listReleases();
    if (mounted) {
      setState(() {
        _current = current;
        _releases = releases;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('回退到旧版本')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Android 不允许直接降级覆盖安装。回退步骤：\n'
                  '1. 先卸载当前 Hydration（饮水数据在云端，不会丢）\n'
                  '2. 回到这里选旧版本下载安装（或用浏览器打开 GitHub Release 下载）\n'
                  '3. 打开旧版，用同一账号登录，记录自动同步回来\n',
                  style: TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text('当前版本：v$_current'),
                const Divider(height: 32),
                if (_releases.isEmpty)
                  const Text('找不到旧版本（还没配置 GitHub 仓库，或没有网络）。'),
                for (final r in _releases)
                  ListTile(
                    title: Text('v${r.version}'),
                    subtitle: Text(
                      r.notes.isEmpty ? '无更新说明' : r.notes,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: FilledButton(
                      onPressed: () => showUpdateDialog(
                        context,
                        currentVersion: _current,
                        release: r,
                      ),
                      child: const Text('下载'),
                    ),
                  ),
              ],
            ),
    );
  }
}
