
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../config/update_config.dart';
import 'error_log_service.dart';

/// GitHub Release 信息
class ReleaseInfo {
  final String tag; // 例如 v1.1.0
  final String version; // 例如 1.1.0
  final String notes; // 更新内容
  final String? apkUrl; // .apk 资产下载地址
  final int apkSize; // 字节，0 = 未知
  final DateTime? publishedAt;

  const ReleaseInfo({
    required this.tag,
    required this.version,
    required this.notes,
    required this.apkUrl,
    required this.apkSize,
    required this.publishedAt,
  });

  factory ReleaseInfo.fromJson(Map<String, dynamic> json) {
    final tag = (json['tag_name'] ?? '').toString();
    String? apkUrl;
    var apkSize = 0;
    final assets = json['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is Map && (a['name'] ?? '').toString().endsWith('.apk')) {
          apkUrl = a['browser_download_url']?.toString();
          apkSize = (a['size'] as num?)?.toInt() ?? 0;
          break;
        }
      }
    }
    return ReleaseInfo(
      tag: tag,
      version: tag.startsWith('v') ? tag.substring(1) : tag,
      notes: (json['body'] ?? '').toString().trim(),
      apkUrl: apkUrl,
      apkSize: apkSize,
      publishedAt: DateTime.tryParse((json['published_at'] ?? '').toString()),
    );
  }
}

/// 自动更新：检查 GitHub Releases、下载 APK、引导 Android 安装。
///
/// 饮水数据独立保存在 Firestore 云端（users/{uid}），覆盖安装新版
/// 不会删除用户资料；本地只缓存错误日志和设置，卸载重装云端数据仍在。
class UpdateService {
  static const _channel = MethodChannel('com.chua.hydration/installer');
  static const _headers = {
    'Accept': 'application/vnd.github+json',
    'User-Agent': 'HydrationApp',
  };

  static Future<String> currentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) return info.version;
    } catch (_) {}
    return UpdateConfig.fallbackVersion;
  }

  /// 语义化版本比较：a > b 返回正数，相等 0，a < b 负数。
  static int compareVersions(String a, String b) {
    List<int> parse(String v) {
      final clean = v.replaceFirst(RegExp(r'^v'), '').split('+').first;
      return clean
          .split('.')
          .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
          .toList();
    }

    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  /// 检查最新版本。没配置仓库、没网、GitHub 出错时返回 null（静默）。
  static Future<ReleaseInfo?> checkLatest() async {
    if (!UpdateConfig.isConfigured) return null;
    try {
      final resp = await http
          .get(Uri.parse(UpdateConfig.latestReleaseApi), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      return ReleaseInfo.fromJson(
          jsonDecode(resp.body) as Map<String, dynamic>);
    } catch (e, s) {
      await ErrorLogService.record(e, s, context: 'checkLatest');
      return null;
    }
  }

  /// 列出所有 Release（版本回退页用）。失败返回空列表。
  static Future<List<ReleaseInfo>> listReleases() async {
    if (!UpdateConfig.isConfigured) return const [];
    try {
      final resp = await http
          .get(Uri.parse(UpdateConfig.releasesApi), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return const [];
      final data = jsonDecode(resp.body);
      if (data is! List) return const [];
      return data
          .whereType<Map<String, dynamic>>()
          .map(ReleaseInfo.fromJson)
          .where((r) => r.apkUrl != null)
          .toList();
    } catch (e, s) {
      await ErrorLogService.record(e, s, context: 'listReleases');
      return const [];
    }
  }

  /// 下载 APK 到缓存目录，onProgress 回报 0.0–1.0。
  /// 下载完校验文件大小与 GitHub 资产大小一致，不一致抛错可重试。
  static Future<File> downloadApk(
    ReleaseInfo release, {
    void Function(double progress)? onProgress,
  }) async {
    final url = release.apkUrl;
    if (url == null) throw Exception('这个版本没有 APK 文件');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/hydration-${release.version}.apk');
    if (await file.exists()) await file.delete();

    final client = http.Client();
    try {
      final request = http.Request('GET', Uri.parse(url))
        ..headers.addAll(_headers);
      final resp = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      if (resp.statusCode != 200) {
        throw Exception('下载失败（HTTP ${resp.statusCode}）');
      }
      final total = resp.contentLength ?? release.apkSize;
      var received = 0;
      final sink = file.openWrite();
      try {
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      final actual = await file.length();
      if (release.apkSize > 0 && actual != release.apkSize) {
        await file.delete();
        throw Exception('下载文件不完整（$actual / ${release.apkSize} 字节），请重新下载');
      }
      if (actual == 0) throw Exception('下载文件为空，请重新下载');
      onProgress?.call(1.0);
      return file;
    } finally {
      client.close();
    }
  }

  /// Android 8+ 是否已允许本 APP 安装未知来源应用。
  static Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 打开系统「允许安装未知应用」设置页。
  static Future<void> openInstallSettings() async {
    await _channel.invokeMethod('openInstallSettings');
  }

  /// 用 FileProvider + ACTION_VIEW 引导系统安装器安装 APK。
  /// 新版必须与旧版同一签名密钥才能覆盖安装（见 README 签名说明）。
  static Future<void> installApk(File file) async {
    await _channel.invokeMethod('installApk', {'path': file.path});
  }
}
