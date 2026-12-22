#!/bin/sh
# UI tests never touch the network. Started with no argument the app asks for live prices, so every test starts it with
# launchOffline (UITests/Settle.swift), which refuses that. Fails when a test calls launch() or activate() itself.
set -eu
cd "$(dirname "$0")/.."
matches=$(grep -rnE '\.(launch|activate)\(\)' UITests --include='*.swift' || true)
if [ -n "$matches" ]; then
    echo "Start the app with launchOffline() instead:" >&2
    echo "$matches" >&2
    exit 1
fi
