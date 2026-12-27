#!/bin/bash
set -e
echo "=================================================="
echo "   KR9 Config Tools Pro - Auto Updater & Builder  "
echo "=================================================="

cd "$(dirname "$0")"

echo "[1/4] Fetching latest packages & dependencies..."
flutter pub get

if [ -d ".git" ]; then
  echo "[2/4] Pulling latest remote code updates..."
  git pull --rebase || true
else
  echo "[2/4] Local workspace verified."
fi

echo "[3/4] Running code analysis & auto-fixes..."
dart fix --apply || true

mkdir -p dist_builds

echo "[4/4] Building Web & macOS releases..."
flutter build web --release
cp -R build/web dist_builds/KR9_Web_App

if [[ "$OSTYPE" == "darwin"* ]]; then
  flutter build macos --release
  cp -R "build/macos/Build/Products/Release/kr9_config_tools_pro.app" "dist_builds/KR9 Config Tools Pro.app"
  pkgbuild --install-location /Applications --component "dist_builds/KR9 Config Tools Pro.app" "dist_builds/KR9_Config_Tools_Pro_Installer.pkg" || true
fi

echo "✅ Update & Build Complete! Output saved in: $(pwd)/dist_builds"
