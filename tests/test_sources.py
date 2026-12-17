import hashlib
import json
import plistlib
import sys
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from scripts.update_sources import update_sources


class Sources(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.full = self.root / "Apollo-Korean-4.2.1.ipa"
        self.noext = self.root / "Apollo-Korean-4.2.1-NOEXTENSIONS.ipa"

    def ipa(self, path, build="17"):
        info = {"CFBundleIdentifier": "org.example.app", "CFBundleShortVersionString": "3.5",
                "CFBundleVersion": build, "MinimumOSVersion": "16.1", "NSCameraUsageDescription": "사진"}
        with ZipFile(path, "w") as archive:
            archive.writestr("Payload/Apollo.app/Info.plist", plistlib.dumps(info, fmt=plistlib.FMT_BINARY))

    def versions(self):
        return json.loads((self.root / "apps.json").read_text())["apps"][0]["versions"]

    def test_variant_sources(self):
        self.ipa(self.full)
        self.ipa(self.noext, "18")
        self.full.with_suffix(".ipa.0.entitlements").write_bytes(plistlib.dumps({"aps-environment": "production"}))
        update_sources("v1-ko.1", [self.full, self.noext], self.root)
        for file, ipa, build, name in [
            ("apps.json", self.full, "17", "Apollo Korean"),
            ("apps_noext.json", self.noext, "18", "Apollo Korean No Extensions"),
        ]:
            data = json.loads((self.root / file).read_text())
            self.assertTrue({"name", "subtitle", "description", "iconURL", "website", "tintColor"} <= data.keys())
            app, = data["apps"]
            self.assertEqual(app["name"], name)
            self.assertTrue({"developerName", "subtitle", "localizedDescription", "iconURL", "tintColor"} <= app.keys())
            self.assertEqual(app["category"], "social")
            self.assertEqual(app["bundleIdentifier"], "org.example.app")
            self.assertEqual(app["appPermissions"], {
                "privacy": {"NSCameraUsageDescription": "사진"},
                "entitlements": ["aps-environment"] if ipa == self.full else [],
            })
            version, = app["versions"]
            self.assertRegex(version.pop("date"), r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
            self.assertIn("한국어", version.pop("localizedDescription"))
            self.assertEqual(version, {
                "version": "3.5", "buildVersion": build, "minOSVersion": "16.1",
                "downloadURL": f"https://github.com/oneulddu/apollo-ko/releases/download/v1-ko.1/{ipa.name}",
                "size": len(ipa.read_bytes()), "sha256": hashlib.sha256(ipa.read_bytes()).hexdigest(),
            })

    def test_history(self):
        for build in ("17", "18"):
            self.ipa(self.full, build)
            update_sources(f"v{build}", [self.full], self.root)
        self.assertEqual([v["buildVersion"] for v in self.versions()], ["18", "17"])
        self.ipa(self.full)
        update_sources("v19", [self.full], self.root)
        previous = self.versions()
        self.assertIn("/v19/", previous[1]["downloadURL"])
        update_sources("v19", [self.full], self.root)
        self.assertEqual(self.versions(), previous)
        self.ipa(self.full, "20")
        update_sources("v19", [self.full], self.root)
        self.assertEqual([v["buildVersion"] for v in self.versions()], ["18", "20"])
        self.assertFalse((self.root / "apps_noext.json").exists())

    def test_invalid_inputs_leave_sources_untouched(self):
        self.ipa(self.full)
        self.ipa(self.noext, "")
        with self.assertRaisesRegex(ValueError, "CFBundleVersion"):
            update_sources("v1", [self.full, self.noext], self.root)
        with self.assertRaises(ValueError):
            update_sources("v1/../bad", [self.full], self.root)
        with self.assertRaises(ValueError):
            update_sources("v1", [self.full, self.full], self.root)
        self.assertFalse((self.root / "apps.json").exists())


if __name__ == "__main__":
    unittest.main()
