#!/usr/bin/env bash
# macOS only: builds the BLE watcher and runs it in Terminal.app, which has Bluetooth permission.
# Output goes to tools/ble-watch.txt. Needs Xcode command line tools (swiftc).
set -euo pipefail
cd "$(dirname "$0")"
swiftc -o ble-watch ble-watch.swift -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker Info.plist
codesign -s - -f ble-watch
rm -f ble-watch.txt
printf '#!/bin/zsh\ncd "%s"\n./ble-watch > ble-watch.txt 2>&1\nexit\n' "$PWD" > run.command
chmod +x run.command
open -a Terminal run.command
echo "Scanning for 150 s. Watch the output with:  tail -f tools/ble-watch.txt"
