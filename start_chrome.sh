#!/bin/bash
cd "$(dirname "$0")"
pkill -f kr9_local_bridge.dart 2>/dev/null || true
nohup dart run bin/kr9_local_bridge.dart > /tmp/kr9_bridge.log 2>&1 &
sleep 1
echo "✅ Local Scanner Bridge started on http://127.0.0.1:49152"
flutter run -d chrome
