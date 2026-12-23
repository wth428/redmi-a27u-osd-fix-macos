#!/bin/zsh
# Stage only the signed bundle. Run Scripts/build.zsh first in a clean checkout.
set -eu
cd "$0:A:h/.."
bundle="build/A27U OSD Recovery.app"
codesign --verify --deep --strict "$bundle"
version="$(plutil -extract CFBundleShortVersionString raw "$bundle/Contents/Info.plist")"
name="A27U-OSD-Recovery-$version-arm64.zip"
mkdir -p dist
[[ ! -e "dist/$name" ]] || { echo "A package already exists for this version."; exit 1; }
ditto -c -k --norsrc --noextattr --noqtn --keepParent "$bundle" "dist/$name"
cd dist
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
