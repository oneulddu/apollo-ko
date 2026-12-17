import argparse
import hashlib
import json
import plistlib
import re
from datetime import datetime, timezone
from pathlib import Path
from zipfile import ZipFile


ICON = "https://apolloreborn.app/assets/icon.png"
TINT = "#F0542D"
WEBSITE = "https://github.com/oneulddu/apollo-ko"


def source(ipa, tag, path, noext, date):
    with ZipFile(ipa) as archive:
        info = plistlib.loads(archive.read("Payload/Apollo.app/Info.plist"))
        privacy = {}
        plists = [info]
        for name in archive.namelist():
            if re.fullmatch(r"Payload/Apollo\.app/PlugIns/[^/]+\.appex/Info\.plist", name):
                plists.append(plistlib.loads(archive.read(name)))
        for plist in plists:
            privacy.update({k: v for k, v in plist.items() if k.endswith("UsageDescription")})
    for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleVersion", "MinimumOSVersion"):
        if not isinstance(info.get(key), str) or not info[key].strip():
            raise ValueError(f"{ipa}: invalid {key}")
    entitlements = set()
    for file in ipa.parent.glob(f"{ipa.name}.*.entitlements"):
        if file.stat().st_size:
            entitlements.update(plistlib.loads(file.read_bytes()))

    name = "Apollo Korean"
    subtitle = "확장 기능과 위젯을 포함한 전체 버전입니다."
    if noext:
        name += " No Extensions"
        subtitle = "확장 기능과 위젯을 제거해 무료 Apple ID에서도 App ID 1개만 사용합니다."
    description = f"Apollo-Reborn에 한국어 UI를 적용한 빌드입니다. {subtitle}"
    digest = hashlib.sha256()
    with ipa.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    entry = {
        "version": info["CFBundleShortVersionString"],
        "buildVersion": info["CFBundleVersion"],
        "date": date,
        "localizedDescription": f"{tag} — {description}",
        "downloadURL": f"{WEBSITE}/releases/download/{tag}/{ipa.name}",
        "size": ipa.stat().st_size,
        "sha256": digest.hexdigest(),
        "minOSVersion": info["MinimumOSVersion"],
    }
    versions = []
    permissions = {"entitlements": sorted(entitlements), "privacy": privacy}
    position = None
    if path.exists():
        old, = json.loads(path.read_text(encoding="utf-8"))["apps"]
        if old["bundleIdentifier"] != info["CFBundleIdentifier"]:
            raise ValueError(f"{path}: bundle identifier changed")
        for item in old["versions"]:
            if (item["downloadURL"] == entry["downloadURL"] or
                    (item["version"], item["buildVersion"]) == (entry["version"], entry["buildVersion"])):
                if position is None:
                    position = len(versions)
                    if item == dict(entry, date=item["date"]):
                        entry["date"] = item["date"]
            else:
                versions.append(item)
        if position:
            permissions = old["appPermissions"]
    versions.insert(position or 0, entry)
    common = {"name": name, "subtitle": subtitle, "iconURL": ICON, "tintColor": TINT}
    app = {
        **common,
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": "Christian Selig · Apollo-Reborn · oneulddu",
        "localizedDescription": description,
        "category": "social",
        "appPermissions": permissions,
        "versions": versions,
    }
    return {**common, "description": description, "website": WEBSITE, "apps": [app]}


def update_sources(tag, ipas, root):
    if not re.fullmatch(r"v[A-Za-z0-9._-]+", tag) or not ipas:
        raise ValueError("Expected a v* release tag and at least one IPA")
    date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    updates = {}
    for ipa in ipas:
        match = re.fullmatch(r"Apollo-Korean-\d+\.\d+\.\d+(-NOEXTENSIONS)?\.ipa", ipa.name)
        if not match:
            raise ValueError(f"Unexpected IPA name: {ipa.name}")
        noext = bool(match[1])
        path = root / ("apps_noext.json" if noext else "apps.json")
        if path in updates:
            raise ValueError(f"Duplicate variant: {ipa.name}")
        updates[path] = source(ipa, tag, path, noext, date)
    for path, data in updates.items():
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    parser.add_argument("ipas", nargs="+", type=Path)
    args = parser.parse_args()
    update_sources(args.tag, args.ipas, Path(__file__).resolve().parents[1])
