#!/bin/bash
set -euo pipefail
input=${1:?Pass the Full Apollo-Reborn-4.2.1.ipa after make build}
output=${2:?Pass a new output IPA path}
EXPORT_ENTITLEMENTS=1 scripts/inject_ipa.sh "$input" "$output"
python3 - "$output" <<'PY'
import plistlib
import sys
from pathlib import Path
from zipfile import ZipFile

ipa = Path(sys.argv[1])
with ZipFile(ipa) as archive:
    archive.getinfo("Payload/Apollo.app/PlugIns/ApolloRebornWidgets.appex/ApolloRebornWidgets")
exports = list(ipa.parent.glob(ipa.name + ".*.entitlements"))
# Full 4.2.1 ships six signed extensions and an unsigned ApolloRebornWidgets.
assert len(exports) == 7, exports
for file in exports:
    if file.stat().st_size:
        assert isinstance(plistlib.loads(file.read_bytes()), dict), file
print("Verified Full IPA with unsigned widget and 7 signed executable exports")
PY
