#!/bin/zsh
# Renders docs/screenshot.png: the status item and its menu with made-up displays (scripts/demo.swift).
set -euo pipefail
cd "${0:A:h}/.."
mkdir -p build docs
swiftc -O -swift-version 5 -o build/demo scripts/demo.swift
DISPLAY_TOGGLE_SHOT="$PWD/docs/screenshot.png" build/demo