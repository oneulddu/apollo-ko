#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/build"
mkdir -p "$out/ApolloKorean.bundle"
cp resources/ko.json "$out/ApolloKorean.bundle/"
flags=(-fobjc-arc -Wall -Wextra -Werror -framework UIKit -framework Foundation)
deployment=apple-ios15.0
if [[ ${1:-} == test ]]; then
    target="$(uname -m)-$deployment-simulator"
    fixture="$out/ApolloReborn.dylib"
    xcrun --sdk iphonesimulator clang -target "$target" "${flags[@]}" -dynamiclib \
        -install_name @executable_path/ApolloReborn.dylib tests/RebornCaller.m -o "$fixture"
    xcrun --sdk iphonesimulator clang -target "$target" "${flags[@]}" \
        src/ApolloKorean.m tests/Runtime.m "$fixture" -o "$out/Runtime"
    device=${SIMULATOR_UDID:-$(xcrun simctl list devices available -j | python3 -c '
import json, re, sys
devices = json.load(sys.stdin)["devices"]
ios = [r for r in devices if ".iOS-" in r]
for runtime in sorted(ios, key=lambda r: list(map(int, re.findall(r"\d+", r))), reverse=True):
    for d in devices[runtime]:
        if ".iPhone-" in d["deviceTypeIdentifier"]:
            print(d["udid"])
            sys.exit()
sys.exit("No iPhone simulator available; set SIMULATOR_UDID")')}
    echo "Headless UIKit: $device"
    exec xcrun simctl spawn --standalone "$device" "$out/Runtime"
fi
lib="$out/ApolloKorean.dylib"
xcrun --sdk iphoneos clang -target "arm64-$deployment" "${flags[@]}" src/ApolloKorean.m -dynamiclib \
    -install_name @rpath/ApolloKorean.dylib -o "$lib"
file "$lib"
[[ $(lipo -archs "$lib") == arm64 ]]
otool -L "$lib" | tee /dev/stderr | awk '
    NR == 2 && $1 != "@rpath/ApolloKorean.dylib" {exit 1}
    NR > 2 && $1 !~ /^\/(System\/Library\/Frameworks|usr\/lib)\// {exit 1}
    /Simulator/ {exit 1}'
