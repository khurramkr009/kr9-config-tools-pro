#!/bin/bash
cd "$(dirname "$0")"
launchctl load "$HOME/Library/LaunchAgents/com.kr9.scannerbridge.plist" 2>/dev/null || true
if ! curl -s http://127.0.0.1:49152 >/dev/null 2>&1; then
  nohup /usr/bin/python3 bin/kr9_bridge.py > /tmp/kr9_bridge.log 2>&1 &
  sleep 1
fi
flutter run -d chrome
