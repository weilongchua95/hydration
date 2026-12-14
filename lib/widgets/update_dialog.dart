
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/error_log_service.dart';
import '../services/update_service.dart';

/// 发现新版弹窗：当前版本、最新版本、更新内容，
/// 下载带进度，失败可重新下载，下载完引导安装。
/// 饮水数据在 Firestore 云端，覆盖安装不会删除用户资料。
Future<void> showUpdateDialog(
  BuildContext context, {
  required String currentVersion,
  required ReleaseInfo release,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(
      currentVersion: currentVersion,
      release: release,
    ),
  );
}

class _UpdateDialog extends StatefulWidget {
  final String currentVersion;
  final ReleaseInfo release;
  const _UpdateDialog({required this.currentVersion, required this.release});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress; // null = 未开始下载
  String? _error;
  File? _downloaded;

  Future<void> _download() async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    try {
      final file = await UpdateService.downloadApk(
        widget.release,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() => _downloaded = file);
      await _install();
    } catch (e, s) {
      await ErrorLogService.record(e, s, context: 'downloadApk');
      if (mounted) {
        setState(() {
          _error = '下载失败，请检查网络后点「重新下载」再试一次。';
          _progress = null;
        });
      }
    }
  }

  Future<void> _install() async {
    final file = _downloaded;
    if (file == null) return;
    try {
      if (!await UpdateService.canInstallPackages()) {
        if (!mounted) return;
        setState(() => _error =
            '需要先允许 Hydration 安装应用：在打开的系统设置里打开「允许安装未知应用」，回来再点「安装」。');
        await UpdateService.openInstallSettings();
        return;
      }
      await UpdateService.installApk(file);
      if (mounted) Navigator.of(context).pop();
    } catch (e, s) {
      await ErrorLogService.record(e, s, context: 'installApk');
      if (mounted) {
        setState(() => _error = '打开安装器失败，可点「重新下载」再试一次。');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release;
    final downloading = _progress != null && _downloaded == null;
    return AlertDialog(
      title: const Text('发现新版本'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('当前版本：v${widget.currentVersion}'),
            Text('最新版本：v${r.version}'),
            const SizedBox(height: 12),
            const Text('更新内容：',
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text(r.notes.isEmpty ? '（这个版本没有写更新内容）' : r.notes),
            const SizedBox(height: 12),
            const Text(
              '饮水数据保存在云端，更新覆盖安装不会删除你的资料和记录。',
              style: TextStyle(color: Colors.blueGrey),
            ),
            if (downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: 6),
              Text('下载中 ${((_progress ?? 0) * 100).toStringAsFixed(0)}%'),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: downloading ? null : () => Navigator.of(context).pop(),
          child: const Text('稍后'),
        ),
        if (_downloaded != null && _error != null)
          FilledButton(
            onPressed: _install,
            child: const Text('安装'),
          ),
        FilledButton(
          onPressed: downloading ? null : _download,
          child: Text(_error != null && _downloaded == null ? '重新下载' : '立即更新'),
        ),
      ],
    );
  }
}

/// 启动时自动检查：有新版才弹窗，没网/没配置/已是最新都静默。
Future<void> checkUpdateOnStartup(BuildContext context) async {
  final current = await UpdateService.currentVersion();
  final latest = await UpdateService.checkLatest();
  if (latest == null || !context.mounted) return;
  if (UpdateService.compareVersions(latest.version, current) > 0 &&
      latest.apkUrl != null) {
    await showUpdateDialog(context,
        currentVersion: current, release: latest);
  }
}
