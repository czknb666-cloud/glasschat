#!/bin/bash
# 在 Mac 上本地出包（没有 GitHub Actions 时用这个）
# 用法: ./scripts/build-mac.sh [true|false 启用端侧模型]
set -euo pipefail
cd "$(dirname "$0")/.."

WITH_FM="${1:-true}"
COND=""
[ "$WITH_FM" = "true" ] && COND="APPLE_FM"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "先装 XcodeGen: brew install xcodegen"
  exit 1
fi

xcodegen generate --spec project.yml

xcodebuild \
  -project GlassChat.xcodeproj \
  -scheme GlassChat \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  SWIFT_ACTIVE_COMPILATION_CONDITIONS="$COND" \
  build

chmod +x scripts/package_ipa.sh
./scripts/package_ipa.sh "build/Build/Products/Release-iphoneos/GlassChat.app" "out/GlassChat-unsigned.ipa"
