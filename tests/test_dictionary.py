import json
from pathlib import Path
import re
import unittest


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate key: {key}")
        result[key] = value
    return result


class DictionaryTests(unittest.TestCase):
    def test_translation_catalog(self):
        path = Path(__file__).resolve().parents[1] / "resources/ko.json"
        data = json.loads(path.read_text(), object_pairs_hook=unique)
        self.assertEqual(set(data), {"chrome", "settings", "reborn", "durations"})
        placeholders = re.compile(r"%(?:\d+\$)?[-+0 #]*\d*(?:\.\d+)?(?:hh|ll|[hlzjtL])?[@diuoxXfFeEgGaAcCsSp%]")
        seen = set()
        for name, group in data.items():
            self.assertTrue(group)
            for key, value in group.items():
                with self.subTest(key=key):
                    self.assertNotIn(key, seen)
                    seen.add(key)
                    self.assertTrue(key.strip() and value.strip())
                    self.assertEqual(placeholders.findall(key), placeholders.findall(value))
                    if name == "durations":
                        self.assertEqual((key.count("#"), value.count("#")), (1, 1))


if __name__ == "__main__":
    unittest.main()
