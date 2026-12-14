import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/user_profile.dart';
import '../providers/app_state.dart';
import '../services/glass_image_service.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';
import 'error_log_screen.dart';
import 'rollback_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _nickname = TextEditingController();
  final _goal = TextEditingController();
  String _identityLabel = kIdentityLabels.first;
  String? _avatarBase64;
  bool _initialized = false;
  bool _busy = false;
  String _currentVersion = '';
  ReleaseInfo? _latestRelease;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    _loadVersionInfo();
  }

  Future<void> _loadVersionInfo() async {
    final current = await UpdateService.currentVersion();
    final latest = await UpdateService.checkLatest();
    if (mounted) {
      setState(() {
        _currentVersion = current;
        _latestRelease = latest;
      });
    }
  }

  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    final current = await UpdateService.currentVersion();
    final latest = await UpdateService.checkLatest();
    if (!mounted) return;
    setState(() {
      _currentVersion = current;
      _latestRelease = latest;
      _checkingUpdate = false;
    });
    if (latest == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('检查不到更新信息（没网或还没配置 GitHub 仓库）')),
      );
    } else if (UpdateService.compareVersions(latest.version, current) > 0) {
      await showUpdateDialog(context,
          currentVersion: current, release: latest);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已经是最新版本')),
      );
    }
  }

  @override
  void dispose() {
    _nickname.dispose();
    _goal.dispose();
    super.dispose();
  }

  void _initFromProfile(UserProfile profile) {
    if (_initialized) return;
    _initialized = true;
    _nickname.text = profile.nickname;
    _goal.text = profile.dailyGoalMl.toString();
    _identityLabel = profile.identityLabel;
    _avatarBase64 = profile.avatarBase64;
  }

  Future<void> _pickAvatar() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 256,
      maxHeight: 256,
      imageQuality: 70,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    setState(() => _avatarBase64 = base64Encode(bytes));
  }

  Future<void> _save() async {
    final state = context.read<AppState>();
    final profile = state.profile;
    if (profile == null) return;
    final goal = int.tryParse(_goal.text.trim());
    if (goal == null || goal <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('每日目标要填正确的毫升数')),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await state.updateProfile(profile.copyWith(
        nickname: _nickname.text.trim(),
        identityLabel: _identityLabel,
        dailyGoalMl: goal,
        avatarBase64: _avatarBase64,
        clearAvatar: _avatarBase64 == null,
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已保存')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final profile = state.profile;
    if (profile != null) _initFromProfile(profile);

    return Scaffold(
      appBar: AppBar(title: const Text('个人设置')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickAvatar,
                child: CircleAvatar(
                  radius: 48,
                  backgroundColor: Colors.blue.shade100,
                  backgroundImage: _avatarBase64 != null
                      ? MemoryImage(base64Decode(_avatarBase64!))
                      : null,
                  child: _avatarBase64 == null
                      ? Text(
                          _nickname.text.isNotEmpty
                              ? _nickname.text.characters.first
                              : '水',
                          style: const TextStyle(
                              fontSize: 36, color: Colors.blue),
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Center(child: Text('点头像换照片')),
            const SizedBox(height: 24),
            TextFormField(
              controller: _nickname,
              decoration: const InputDecoration(
                labelText: '昵称',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _identityLabel,
              decoration: const InputDecoration(
                labelText: '身份标签',
                border: OutlineInputBorder(),
              ),
              items: kIdentityLabels
                  .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                  .toList(),
              onChanged: (v) =>
                  setState(() => _identityLabel = v ?? _identityLabel),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _goal,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '每日饮水目标（ml）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final goal in [1500, 2000, 2500, 3000])
                  ChoiceChip(
                    label: Text('$goal ml'),
                    selected: _goal.text == '$goal',
                    onSelected: (_) => setState(() => _goal.text = '$goal'),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('保存', style: TextStyle(fontSize: 18)),
            ),
            const Divider(height: 40),
            if (profile != null)
              Text('当前账号：${profile.email}（${profile.identityLabel}）'),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await state.logout();
              },
              icon: const Icon(Icons.logout),
              label: const Text('退出登录 / 切换账号'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '退出登录不会删除云端数据，换个账号登录就是另一个人的记录，互不干扰。',
              style: TextStyle(color: Colors.blueGrey),
            ),
            const Divider(height: 40),
            const Text('我的玻璃人',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
              '上传一张你的照片，APP 会自动抠出人物、做成玻璃质感，'
              '喝水时水位就在你的轮廓里面涨。不上传就用默认玻璃人。',
              style: TextStyle(color: Colors.blueGrey),
            ),
            const SizedBox(height: 12),
            if (profile?.glassImageBase64 != null) ...[
              Center(
                child: Image.memory(
                  base64Decode(profile!.glassImageBase64!),
                  height: 180,
                ),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      final appState = context.read<AppState>();
                      final current = appState.profile;
                      if (current == null) return;
                      setState(() => _busy = true);
                      try {
                        final base64 =
                            await GlassImageService.pickAndMakeGlass();
                        if (base64 != null) {
                          await appState.updateProfile(
                              current.copyWith(glassImageBase64: base64));
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('玻璃人做好了，去首页看看')),
                            );
                          }
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(e
                                    .toString()
                                    .replaceFirst('Exception: ', ''))),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              icon: const Icon(Icons.upload),
              label: Text(profile?.glassImageBase64 == null
                  ? '上传我的玻璃人'
                  : '换一张照片重做玻璃人'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            if (profile?.glassImageBase64 != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final appState = context.read<AppState>();
                  final current = appState.profile;
                  if (current == null) return;
                  await appState
                      .updateProfile(current.copyWith(clearGlass: true));
                },
                icon: const Icon(Icons.restore),
                label: const Text('恢复默认玻璃人'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ],
            const Divider(height: 40),
            const Text('喝水提醒',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('开启喝水提醒'),
              subtitle: const Text('按目标和间隔算好节奏，到时间通知你小口喝水'),
              value: state.reminderSettings.enabled,
              onChanged: (v) => state.updateReminderSettings(
                  state.reminderSettings.copyWith(enabled: v)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('提示音'),
              value: state.reminderSettings.sound,
              onChanged: state.reminderSettings.enabled
                  ? (v) => state.updateReminderSettings(
                      state.reminderSettings.copyWith(sound: v))
                  : null,
            ),
            const SizedBox(height: 4),
            const Text('提醒间隔'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final minutes in [30, 45, 60])
                  ChoiceChip(
                    label: Text('$minutes 分钟'),
                    selected: state.reminderSettings.intervalMinutes == minutes,
                    onSelected: (_) => state.updateReminderSettings(
                        state.reminderSettings
                            .copyWith(intervalMinutes: minutes)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              '每次建议量控制在 100-250ml 小口慢饮，错过没喝会自动重算，不会一次硬灌。',
              style: TextStyle(color: Colors.blueGrey),
            ),
            const Divider(height: 40),
            const Text('版本与更新',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text('当前版本：v$_currentVersion'),
            Text(_latestRelease == null
                ? '最新版本：未知（还没检查到）'
                : '最新版本：v${_latestRelease!.version}'),
            if (_latestRelease != null &&
                _latestRelease!.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('最新版更新内容：',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Text(_latestRelease!.notes),
            ],
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _checkingUpdate ? null : _checkUpdate,
              icon: const Icon(Icons.system_update),
              label: Text(_checkingUpdate ? '检查中…' : '检查更新'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '饮水数据保存在云端，更新覆盖安装不会删除你的资料和记录。',
              style: TextStyle(color: Colors.blueGrey),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const RollbackScreen()),
              ),
              icon: const Icon(Icons.history),
              label: const Text('回退到旧版本'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ErrorLogScreen()),
              ),
              icon: const Icon(Icons.bug_report_outlined),
              label: const Text('错误日志'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
