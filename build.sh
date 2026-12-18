#!/bin/bash
# Builds Refrain.app next to this script. Needs Xcode or its Command Line Tools.
# With --open it also starts the new version, which is what "Update Refrain" uses.
set -euo pipefail
cd "$(dirname "$0")"
exec > >(tee build.log) 2>&1   # keeps a copy of any errors
echo "Building Refrain. This can take a minute or two..."
TARGET="$(uname -m)-apple-macos14.2"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Everything is made in a temporary place, so a failed build leaves the old app alone.
NEW="$WORK/Refrain.app"
mkdir -p "$NEW/Contents/MacOS" "$NEW/Contents/Resources"
xcrun clang -O2 -target "$TARGET" -c Sources/EQ.c -o "$WORK/EQ.o"
xcrun clang -O2 -target "$TARGET" -c Sources/Meter.c -o "$WORK/Meter.o"
xcrun swiftc -O -swift-version 5 -parse-as-library \
    -target "$TARGET" -import-objc-header Sources/Bridge.h \
    Sources/*.swift "$WORK/EQ.o" "$WORK/Meter.o" -o "$NEW/Contents/MacOS/Refrain"
cp Info.plist "$NEW/Contents/Info.plist"
cp Refrain.icns "$NEW/Contents/Resources/Refrain.icns"
xattr -cr "$NEW"   # stray Finder tags make codesign fail
codesign --force --sign - "$NEW"

# Close the old version, wait until it has gone, then swap.
# "pkill" and "pgrep" skip the program that started this script, and "Update Refrain" starts it from Refrain itself.
running() { ps -axco command | grep -xE 'Refrain|Perch' > /dev/null; }
if running; then echo "Closing the old version"; fi
killall Refrain Perch 2> /dev/null || true  # Perch was the old name
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    running || break
    sleep 0.2
done
if running; then
    echo "The old version didn't close by itself, so it is being stopped."
    killall -9 Refrain Perch 2> /dev/null || true
    sleep 0.5
fi
rm -rf Refrain.app
mv "$NEW" Refrain.app
echo "Built $PWD/Refrain.app"
if [ "${1:-}" = "--open" ]; then
    # "open" only wakes a running copy, and can fail right after one has closed.
    for _ in 1 2 3 4 5; do
        open "$PWD/Refrain.app" || true
        sleep 1
        if running; then echo "Started the new version"; break; fi
    done
fi
