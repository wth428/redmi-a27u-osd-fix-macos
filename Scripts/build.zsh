#!/bin/zsh
# Offline checks and local build. This script never opens the app or talks to a display.
set -eu
cd "$0:A:h/.."
[[ "$(uname -m)" == arm64 && "$(uname -s)" == Darwin ]] || { echo "Build on an Apple Silicon Mac."; exit 1; }
mkdir -p build/cache
target=arm64-apple-macosx14.0
cc=(xcrun clang -target "$target" -std=c11 -O2 -Wall -Wextra -Werror)
swift=(xcrun swiftc -swift-version 5 -target "$target" -module-cache-path "$PWD/build/cache" -warnings-as-errors)
model=(Sources/History.swift Sources/Model.swift)
"$cc[@]" -c Sources/Reader.c -o build/Reader.o
"$cc[@]" -c Tests/Mock.c -o build/Mock.o
mock=(build/Reader.o build/Mock.o)
"$cc[@]" "$mock[@]" Tests/TestReader.c -o build/testReader
check_mock() {
    local symbols="$(nm -u "$1")"
    [[ -n "$symbols" && "$symbols" != *IOAVService* ]] || { echo "Unexpected I/O linkage"; exit 2; }
}
check_mock build/testReader
build/testReader
tests=("$swift[@]" -D OFFLINE_TESTS -import-objc-header Tests/Mock.h "$mock[@]" "$model[@]")
"$tests[@]" Tests/TestModel.swift -o build/testModel
check_mock build/testModel
build/testModel
"$tests[@]" Sources/UI.swift Tests/TestWindow.swift -o build/testWindow
check_mock build/testWindow

"$cc[@]" -c Sources/MacBus.c -o build/MacBus.o
"$swift[@]" -import-objc-header Sources/Reader.h -framework IOKit -O build/Reader.o build/MacBus.o \
    "$model[@]" Sources/UI.swift Sources/main.swift -o build/A27Recovery
"$swift[@]" Scripts/Icon.swift -o build/art
build/art
iconutil --convert icns --output build/Menu.icns build/Menu.iconset
plutil -lint Sources/Info.plist
bundle="build/A27U OSD Recovery.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp Sources/Info.plist "$bundle/Contents/Info.plist"
cp build/A27Recovery "$bundle/Contents/MacOS/A27Recovery"
cp build/Menu.icns "$bundle/Contents/Resources/Menu.icns"
cp LICENSE THIRD_PARTY.md "$bundle/Contents/Resources/"
codesign --force --timestamp=none --sign - "$bundle"
codesign --verify --deep --strict "$bundle"
echo "Built $bundle. Run build/testWindow in a desktop session for additional offline UI tests."
