#!/bin/zsh
# Renders docs/screenshot.png (Chinese) and docs/screenshot-en.png (English):
# the status item and its menu with made-up displays (scripts/demo.swift).
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p build docs
swiftc -O -swift-version 5 -o build/demo scripts/demo.swift
DISPLAY_TOGGLE_LANG=zh-Hans DISPLAY_TOGGLE_SHOT="$PWD/docs/screenshot.png" build/demo
DISPLAY_TOGGLE_LANG=en DISPLAY_TOGGLE_SHOT="$PWD/docs/screenshot-en.png" build/demo