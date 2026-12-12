#!/bin/bash
# 把 xcodebuild 产出的 .app 打成 iOS 越狱/侧载用的未签名 .ipa
#
# 用法: ./scripts/package_ipa.sh <app 路径> <输出 ipa 路径> [显示名]
set -euo pipefail

APP_PATH="${1:?缺少 .app 路径}"
OUT_IPA="${2:?缺少输出 .ipa 路径}"
LABEL="${3:-GlassChat}"

if [ ! -d "$APP_PATH" ]; then
  echo "找不到 app: $APP_PATH" >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/Payload"
cp -R "$APP_PATH" "$WORK/Payload/"
APP_NAME="$(basename "$APP_PATH")"

# 未签名包：清掉残留签名，避免侧载工具重复签名时报错
find "$WORK/Payload/$APP_NAME" -name "_CodeSignature" -type d -exec rm -rf {} + 2>/dev/null || true
find "$WORK/Payload/$APP_NAME" -name "embedded.mobileprovision" -delete 2>/dev/null || true
xattr -cr "$WORK/Payload/$APP_NAME" 2>/dev/null || true

case "$OUT_IPA" in
  /*) ABS_IPA="$OUT_IPA" ;;
  *)  ABS_IPA="$PWD/$OUT_IPA" ;;
esac

mkdir -p "$(dirname "$ABS_IPA")"
( cd "$WORK" && zip -qry "$ABS_IPA" Payload )

echo "✅ 生成 $ABS_IPA"
ls -lh "$OUT_IPA"
echo "BundleID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Info.plist" 2>/dev/null || echo unknown)"
echo "版本    : $(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Info.plist" 2>/dev/null || echo unknown)"
echo "说明    : 这是未签名包，用 Sideloadly / AltStore / TrollStore 等工具自签安装。"
