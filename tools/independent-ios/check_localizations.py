#!/usr/bin/env python3
"""Static resource regression tests; no private dependency or iOS SDK required."""
from collections import Counter
from pathlib import Path
import plistlib
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
APP = ROOT / "Telegram/Telegram-iOS"
SETTINGS = ROOT / "Nicegram/NGSettingsBundle/Settings.bundle"
ENTRY = re.compile(r'"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)"\s*;')
SKIP = re.compile(r'\s+|/\*.*?\*/|//[^\n]*', re.S)
TOKEN = re.compile(r'%(?:%|[1-9]\d*\$(?:ll|l|z|h)?[@diufFsScCxXoOgGeE]|(?:ll|l|z|h)?[@diufFsScCxXoOgGeE]|[1-9]\d*)')


def read_strings(path):
    source = path.read_text(encoding="utf-8-sig")
    output = {}
    offset = 0
    while offset < len(source):
        skip = SKIP.match(source, offset)
        if skip:
            offset = skip.end()
            continue
        match = ENTRY.match(source, offset)
        if not match:
            raise ValueError(f"{path}: unsupported resource syntax at offset {offset}")
        key, value = match.groups()
        if key in output:
            raise ValueError(f"{path}: duplicate key {key}")
        output[key] = value
        offset = match.end()
    return output


def placeholders(value):
    return Counter(TOKEN.findall(value))


class LocalizationTest(unittest.TestCase):
    def test_legacy_key_parity(self):
        english = read_strings(APP / "en.lproj/NiceLocalizable.strings")
        resources = sorted(APP.glob("*.lproj/NiceLocalizable.strings"))
        self.assertEqual(len(resources), 14)
        self.assertGreaterEqual(len(english), 187)
        for resource in resources:
            with self.subTest(locale=resource.parent.stem):
                values = read_strings(resource)
                self.assertEqual(set(values), set(english))
                self.assertTrue(all(value.strip() for value in values.values()))

    def test_vi_format_tokens(self):
        en = read_strings(APP / "en.lproj/NiceLocalizable.strings")
        vi = read_strings(APP / "vi.lproj/NiceLocalizable.strings")
        for key in en:
            with self.subTest(key=key):
                self.assertEqual(placeholders(en[key]), placeholders(vi[key]))

    def test_error_is_meaningful(self):
        for locale in ("en", "vi"):
            table = read_strings(APP / f"{locale}.lproj/NiceLocalizable.strings")
            self.assertNotEqual(table["Nicegram.Alert.BaseError"], "Nicegram.Alert.BaseError")

    def test_ios_settings(self):
        en = read_strings(SETTINGS / "en.lproj/Root.strings")
        vi = read_strings(SETTINGS / "vi.lproj/Root.strings")
        self.assertEqual(set(en), set(vi))
        root = plistlib.loads((SETTINGS / "Root.plist").read_bytes())
        for item in root["PreferenceSpecifiers"]:
            for field in ("Title", "FooterText"):
                if field in item:
                    self.assertIn(item[field], vi)

    def test_permission_key_parity(self):
        en = read_strings(APP / "en.lproj/InfoPlist.strings")
        vi = read_strings(APP / "vi.lproj/InfoPlist.strings")
        self.assertEqual(set(en), set(vi))
        self.assertTrue(all(value.strip() for value in vi.values()))
        build = (ROOT / "Telegram/BUILD").read_text()
        usage_keys = set(re.findall(r"<key>(NS[A-Za-z]+UsageDescription)</key>", build))
        self.assertTrue(usage_keys <= set(vi))

    def test_intent_vocabulary(self):
        en = plistlib.loads((APP / "en.lproj/AppIntentVocabulary.plist").read_bytes())
        vi = plistlib.loads((APP / "vi.lproj/AppIntentVocabulary.plist").read_bytes())
        self.assertEqual([entry["IntentName"] for entry in en["IntentPhrases"]], [entry["IntentName"] for entry in vi["IntentPhrases"]])
        self.assertTrue(all(entry["IntentExamples"] for entry in vi["IntentPhrases"]))

    def test_intro_offline_resources(self):
        vi = read_strings(APP / "vi.lproj/NGIntro.strings")
        intro_keys = {f"Tour.Title{i}" for i in range(1, 7)} | {f"Tour.Text{i}" for i in range(1, 7)}
        intro_keys |= {"Tour.StartButton", "VoiceOver.Common.Page", "Items.NOfM"}
        self.assertEqual(set(vi), intro_keys)
        self.assertEqual(placeholders(vi["Items.NOfM"]), Counter({"%1$@": 1, "%2$@": 1}))
        build = (ROOT / "Telegram/BUILD").read_text()
        self.assertIn('"Telegram-iOS/vi.lproj/NGIntro.strings"', build)
        self.assertTrue(all(value.strip() for value in vi.values()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
