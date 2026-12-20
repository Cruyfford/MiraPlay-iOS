#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="$(mktemp -d)"
app="$out/Payload/MiraPlay.app"
mkdir -p "$app"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos swiftc -swift-version 5 -parse-as-library -target arm64-apple-ios16.0 -sdk "$sdk" -O App.swift -o "$app/MiraPlay"
cp Info.plist player.js Icon.png "$app/"
plutil -lint "$app/Info.plist"
target="$PWD/MiraPlay-unsigned.ipa"
rm -f "$target"
(cd "$out" && zip -qr "$target" Payload)
unzip -t "$target"
