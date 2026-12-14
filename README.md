# Hydration 喝水记录 APP

真正可安装的 Android APP（Flutter），不是网页快捷方式。
玻璃人水位动画、邮箱账号、每人数据隔离、云端同步。

- 包名：`com.chua.hydration`
- 每日目标默认 2000ml，可自定义
- 数据结构：`users/{uid}` 个人资料，`users/{uid}/days/{yyyy-MM-dd}` 每日记录
- 安全规则：`firestore.rules`，只有本人（`request.auth.uid == uid`）能读写自己的数据

---

## 第一步：配置 Firebase（手机浏览器就能完成）

只需要做一次。全部在手机浏览器打开 https://console.firebase.google.com ，
用你的 Google 账号登录。

### 1. 创建项目
1. 点「创建项目 / Add project」
2. 项目名写 `Hydration`，点继续
3. Google Analytics 可以关掉，点「创建项目」，等它完成

### 2. 开启邮箱登录
1. 左边菜单「Authentication」→「开始使用 / Get started」
2. 「Sign-in method」页签 → 点「电子邮件地址/密码 Email/Password」
3. 打开第一个开关（启用），保存

### 3. 创建 Firestore 数据库
1. 左边菜单「Firestore Database」→「创建数据库」
2. 选「以生产模式启动 / Production mode」，下一步
3. 地区选离你近的（例如 asia-southeast1 新加坡），点启用

### 4. 贴上安全规则（最重要，数据隔离靠这个）
1. Firestore 页面上方「规则 / Rules」页签
2. 把编辑框里原有内容全部删掉
3. 打开本项目根目录的 `firestore.rules`，全文复制贴进去
4. 点「发布 / Publish」

这条规则的意思：每个用户只能读写 `users/自己UID` 底下的数据，
看不到也改不了别人的。

### 5. 注册 Android 应用并下载配置文件
1. 项目总览页点 Android 图标（或齿轮 → 项目设置 → 你的应用 → 添加应用 → Android）
2. Android 软件包名称填：`com.chua.hydration`（一定要一模一样）
3. 应用昵称填 `Hydration`，SHA-1 可以先不填，点「注册应用」
4. 下载 `google-services.json` 文件
5. 后面的步骤（添加 SDK 等）直接跳过/下一步到完成，代码里已经写好了

---

## 第二步：把 google-services.json 放进项目（二选一）

### 方法 A：GitHub Actions 云端编译（推荐，不用电脑）
1. 在手机上注册/登录 GitHub，新建一个仓库（例如 `hydration`），
   把本项目全部文件上传到仓库（手机浏览器或 GitHub APP 都可以）
2. 把 `google-services.json` 转成 base64：
   手机浏览器搜「base64 encode file online」之类工具，上传文件得到一串文字，复制
3. 仓库页面 → Settings → Secrets and variables → Actions →
   New repository secret
   - Name 填：`GOOGLE_SERVICES_JSON_BASE64`
   - Secret 粘贴刚才那串 base64，保存
4. 仓库页面 → Actions → 「Build Hydration APK」→ Run workflow
5. 等几分钟跑完，点进这次运行，底部 Artifacts 下载 `hydration-apk`，
   解压得到 `app-release.apk`

注意：`google-services.json` 不要直接提交进公开仓库，用 Secret 的方式放。

### 方法 B：本地电脑编译
1. 把下载的 `google-services.json` 放到 `android/app/google-services.json`
2. 装好 Flutter 后在项目根目录运行：
   ```
   flutter pub get
   flutter build apk --release
   ```
3. APK 在 `build/app/outputs/flutter-apk/app-release.apk`

没有 `google-services.json` 时项目也能编译，但打开 APP 会显示
「未配置 Firebase」提示页，注册登录不能用。放好文件重新编译即可。

---

## 第三步：安装到手机

1. 把 `app-release.apk` 传到手机（或直接在手机上下载）
2. 点开安装；如果提示「未知来源」，按提示允许这个来源安装
3. 打开 APP，注册账号（邮箱+密码，选身份标签），开始记录喝水

换手机时用同一账号登录，记录会自动同步过来。
退出登录不会删除云端数据；切换账号就是另一个人的独立记录。

---

## 功能一览

- 邮箱注册 / 登录 / 退出 / 切换账号，身份标签：自己/女朋友/男朋友/朋友/家人
- 玻璃人水位：蓝色渐变水+波浪+泡泡，按完成百分比从脚往上填，
  不同进度有不同状态文案
- 快捷按钮 200 / 250 / 300 / 500ml / 1 公升 + 自定义量
- 当天累计、完成百分比、还差多少、每一杯的时间记录
- 撤销上一杯；新的一天自动按本地日期开新记录（进度归零）
- 历史页：最近 30 天列表、达标天数、平均量、最近 7 天柱状图
- 设置页：昵称、身份标签、头像（相册选图）、每日目标

## 说明

- Release 包目前用 debug 签名，个人安装没问题；要上架应用商店需换自己的 keystore。
- 头像图片缩小后以 base64 存在 Firestore 个人资料里，不需要开通 Storage。

---

## 自动更新与错误监测（第一版已集成）

### 自动更新怎么工作
- 每次启动 APP，自动向 GitHub API 查
  `repos/{owner}/{repo}/releases/latest`，有新版（语义化版本比较，
  pubspec `version` 对 release tag `vX.Y.Z`）就弹窗：
  当前版本、最新版本、更新内容，按钮「立即更新」「稍后」。
- 点更新后下载 Release 里的 `.apk`（带进度、校验文件大小），
  用 FileProvider + 系统安装器引导安装。下载/安装失败会显示错误和
  「重新下载」按钮，可以重试。
- 设置页「版本与更新」显示当前版本、最新版本、更新内容，
  有手动「检查更新」按钮。
- Android 8+ 第一次更新时，系统会要求允许 Hydration 安装未知应用：
  APP 会引导打开系统设置，打开开关后回来点「安装」即可。
  权限已写进 AndroidManifest：`INTERNET`、`REQUEST_INSTALL_PACKAGES`。
- 没网、GitHub 出错、还没配置仓库时，启动检查静默跳过，不打扰。

### 你要改的一个配置（GitHub 仓库名）
打开 `lib/config/update_config.dart`，把
`githubOwner = 'YOUR_GITHUB_USERNAME'` 改成你的 GitHub 用户名，
`githubRepo` 改成你的仓库名。没改之前自动更新不会生效（静默跳过）。

### 数据不会因更新丢失
饮水数据只保存在 Firestore 云端（`users/{uid}` 和
`users/{uid}/days/{日期}`），不在手机本地。覆盖安装新版、
甚至卸载重装，重新登录同一账号记录都还在。
手机本地只缓存错误日志（排障用）和少量设置缓存，不含饮水数据。

### 错误监测（Crashlytics + 本地日志）
- 已集成 Firebase Crashlytics：Flutter 框架错误和未捕获异步错误
  自动上报；同时最近 100 条错误存在手机本地，
  设置页「错误日志」可查看、复制、清空。
- **你要在 Firebase 控制台做一步**：左边菜单「Crashlytics」→
  点「启用 / Enable Crashlytics」（项目 hydration-edba2）。
  没启用时云端不上报，但本地日志照常记录，APP 不会崩。
- 没有 `google-services.json` 时，google-services 和 Crashlytics
  两个 gradle 插件都不会启用，构建不会因此失败。

### APK 签名（最重要，决定能不能覆盖更新）
- 正式 release keystore 已生成，放在项目**外面**的安全位置
  （不在源码 zip 里、不要提交 GitHub）：
  `~/workspace/hydration-app/keystore/hydration-release.p12`，
  密码和证书指纹记在同目录 `KEYSTORE-INFO.md`（仅本机）。
- **所有版本必须用同一把密钥签名**，用户才能覆盖安装更新。
  换了签名，新版装不上，只能卸载重装。密钥丢了就永远发不了
  可覆盖安装的更新，务必另外备份到安全地方（密码管理器/加密云盘）。
- 本地编译：复制 `android/key.properties.example` 为
  `android/key.properties` 填真值（已 gitignore）。
- GitHub Actions：在仓库 Secrets 加三个：
  `KEYSTORE_BASE64`（.p12 文件的 base64）、`KEYSTORE_PASSWORD`、
  `KEY_ALIAS`（填 `hydration`）。workflow 自动解码并签名，
  还会打印 APK 证书 SHA-256，每次发布核对与上一版相同。
- 没配签名 Secrets 时 APK 用 debug 签名，只能测试，
  不能覆盖正式版安装。

### 发布新版流程（每次照做）
1. 改 `pubspec.yaml` 的 `version`（例如 `1.1.0+2`）。
2. 先备份源码：跑 `scripts/release_backup.sh`，
   备份到 `backups/日期-版本/`（含源码 zip 和已有 APK，旧备份不删）。
3. 提交代码，打 tag 并推送：
   `git tag v1.1.0 && git push origin v1.1.0`
4. GitHub Actions `release.yml` 自动：备份源码 zip、
   正式签名编译 APK、验证签名、发布 GitHub Release
   （APK + 源码备份两个资产）。**旧版本 Release 和 APK 永远保留不删。**
5. 在 Release 页面编辑更新说明（APP 弹窗显示的就是这段文字）。
6. 用户下次打开 APP 就会收到更新提示。

### 版本回退方案
- APP 内：设置页「回退到旧版本」列出 GitHub Releases 全部旧版，
  可下载安装。GitHub Release 页面也可手动下载旧 APK。
- **Android 不允许直接降级覆盖安装**：回退要先卸载当前版本，
  再安装旧版 APK。饮水数据在云端，卸载不丢，
  旧版登录同一账号记录自动同步回来。
- 回退前确认旧版 APK 也是同一把签名密钥签的（本项目所有正式版都是）。
