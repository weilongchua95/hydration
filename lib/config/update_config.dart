
/// 自动更新的集中配置。
///
/// 发布前只需要改这里两个值，改成你自己的 GitHub 仓库：
/// 例如仓库地址是 https://github.com/chuaweilong/hydration
/// 就把 githubOwner 改成 'chuaweilong'，githubRepo 改成 'hydration'。
/// 还没改（占位值）时，APP 启动检查更新会静默跳过，不打扰用户。
class UpdateConfig {
  static const String githubOwner = 'weilongchua95';
  static const String githubRepo = 'hydration';

  /// 本地兜底版本号（正常从系统读取 pubspec 的 version，读不到时用这个）
  static const String fallbackVersion = '1.0.1';

  static bool get isConfigured => githubOwner.isNotEmpty;

  static String get latestReleaseApi =>
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases/latest';

  static String get releasesApi =>
      'https://api.github.com/repos/$githubOwner/$githubRepo/releases?per_page=20';
}
