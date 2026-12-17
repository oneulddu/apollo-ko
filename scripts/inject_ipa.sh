#!/bin/bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
build="$root/build"
input=${1:-}
output=${2:-"$build/Apollo-Korean.ipa"}
[[ ! -e "$output" ]] || { echo "Output exists: $output" >&2; exit 1; }
[[ -f "$build/ApolloKorean.dylib" && -f "$build/ApolloKorean.bundle/ko.json" ]] ||
    { echo 'Run make build first' >&2; exit 1; }
work=$(mktemp -d "${TMPDIR:-/tmp}/apollo-ko.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
if [[ -z "$input" ]]; then
    input="$work/input.ipa"
    curl -fsSL https://github.com/Apollo-Reborn/Apollo-Reborn/releases/download/v1.15.11_4.2.1/Apollo-Reborn-4.2.1-NOEXTENSIONS.ipa -o "$input"
fi
app="$work/Payload/Apollo.app"
TMPDIR="$work" cyan -i "$input" -o "$app" -f "$build/ApolloKorean.dylib" "$build/ApolloKorean.bundle"

# cyan 1.4.4 injects weak dependencies. Require this exact dylib and leave all others alone.
ldid -e "$app/Apollo" > "$work/entitlements.plist"
python3 - "$app/Apollo" <<'PY'
import struct, sys
with open(sys.argv[1], "r+b") as f:
    if f.read(4) != b'\xcf\xfa\xed\xfe':
        sys.exit("Expected a thin 64-bit Mach-O")
    f.seek(16)
    count, = struct.unpack('<I', f.read(4))
    offset = 32
    matches = []
    for _ in range(count):
        f.seek(offset)
        cmd, size, name = struct.unpack('<III', f.read(12))
        if cmd in (0x80000018, 0xc) and name < size:
            f.seek(offset + name)
            if f.read(size - name).split(b'\0')[0] == b'@rpath/ApolloKorean.dylib':
                matches.append(offset)
        offset += size
    if len(matches) != 1:
        sys.exit("Expected exactly one ApolloKorean dependency")
    f.seek(matches[0])
    f.write(struct.pack('<I', 0xc))
PY
if [[ -s "$work/entitlements.plist" ]]; then
    ldid -S"$work/entitlements.plist" "$app/Apollo"
else
    ldid -S "$app/Apollo"
fi
(cd "$work" && zip -qry output.ipa Payload)
ipa="$work/output.ipa"
unzip -p "$ipa" Payload/Apollo.app/Apollo > "$work/verify"
otool -l "$work/verify" | awk '
    $1=="cmd" {cmd=$2}
    cmd=="LC_LOAD_DYLIB" && $1=="name" && $2=="@rpath/ApolloKorean.dylib" {print cmd,$2; found++}
    END {exit found!=1}'
unzip -p "$ipa" Payload/Apollo.app/ApolloKorean.bundle/ko.json | cmp - "$build/ApolloKorean.bundle/ko.json"
unzip -t "$ipa" Payload/Apollo.app/Frameworks/ApolloKorean.dylib
echo "Verified Payload/Apollo.app/ApolloKorean.bundle/ko.json"
mv "$ipa" "$output"
echo "$output"
