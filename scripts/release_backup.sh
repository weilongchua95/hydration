#!/usr/bin/env bash
# 每次发布新版前先跑这个脚本：备份源码到 backups/带日期目录，
# 如果已有编译好的 APK 也一并备份。旧备份不要删，回退要用。
set -euo pipefail
cd "$(dirname "$0")/.."
STAMP=$(date +%Y%m%d-%H%M%S)
VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}')
DEST="backups/${STAMP}-v${VERSION}"
mkdir -p "$DEST"
zip -r "$DEST/hydration-source-v${VERSION}.zip" . \
  -x ".git/*" "build/*" "backups/*" "android/app/google-services.json" \
     "android/key.properties" "*.p12" "*.jks" "*.keystore" > /dev/null
if [ -f build/app/outputs/flutter-apk/app-release.apk ]; then
  cp build/app/outputs/flutter-apk/app-release.apk "$DEST/hydration-v${VERSION}.apk"
fi
echo "已备份到 $DEST"
echo "发布步骤：改 pubspec.yaml 的 version -> 跑本脚本备份 -> git tag vX.Y.Z -> git push origin vX.Y.Z"
echo "GitHub Actions 会自动编译签名 APK 并发布 Release，旧版本保留不删。"
