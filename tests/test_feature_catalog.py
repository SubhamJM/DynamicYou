"""Catalog contracts shared by the shell, shortcut guide and installer."""
import json
from pathlib import Path
import re
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SHELL = ROOT / "quickshell"
sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(SHELL / "scripts"))
from feature_catalog import read_catalog
from keybinds_parser import parse_hypr_lua


class FeatureCatalogTests(unittest.TestCase):
    def test_legacy_routes_and_forwarders(self):
        items = read_catalog(SHELL)
        pages = {row["route"]: Path(row["page"]) for row in items if "page" in row}
        previous = """launcher theme wallpaper wallsort lockscreen transition deviceHub anime
            bluetooth hotspot wifi recorder battery powermenu calendar shelf activities clipboard
            notifications utility music more scrollShot developer phone ambient mixer recognize
            profiles notes cheatsheet pixiv wallhaven translate imageText taskmanager""".split()
        self.assertFalse(set(previous) - pages.keys())
        for name in previous:
            page = pages[name]
            self.assertEqual(page.parts[0], "features")
            wrapper = (SHELL / "modules" / page.name).read_text()
            self.assertIn(f'import "../{page.parent}" as Impl', wrapper)
            self.assertIn(f"Impl.{page.stem} {{}}", wrapper)

    def test_visible_entries_and_order(self):
        items = read_catalog(SHELL)
        sections = {}
        for item in items:
            if "section" in item:
                sections.setdefault(item["section"], []).append(item["order"])
            if "keywords" in item or "section" in item:
                self.assertTrue(item.get("page") or item["route"].split("/")[0] in {
                    "calendar", "utility", "capture", "screenRuler", "overview", "settings",
                    "widgets", "appearance", "liveCrop", "annotate", "radialWallpaper", "lens"})
        self.assertEqual(set(sections), {"Workspace", "System", "Desktop", "Clock & media"})
        for positions in sections.values():
            self.assertEqual(sorted(positions), list(range(len(positions))))

    def test_moved_assets_and_scripts_resolve(self):
        for folder in ("features", "components", "surfaces"):
            for component in (SHELL / folder).rglob("*.qml"):
                source = component.read_text()
                for name in re.findall(r'Qt.resolvedUrl\("([^"]+)"', source):
                    asset = component.parent / name.partition("?")[0]
                    self.assertTrue(asset.exists(), f"{component.name} references {name}")
                for name in re.findall(r'Quickshell.shellPath\("(scripts/[^"]+)"\)', source):
                    self.assertTrue((SHELL / name).is_file(), f"{component.name} references {name}")
        mixer = SHELL / "features/ambient/AmbientMixer.qml"
        source = mixer.read_text()
        prefix = re.search(r'Qt.resolvedUrl\("([^"]+)" \+ mix.tracks', source)[1]
        for track in re.findall(r'file: "(.*?)"', source):
            self.assertTrue((mixer.parent / (prefix + track + ".ogg")).is_file())

    def test_invalid_releases_are_rejected(self):
        item = dict(route="example", title="Example", group="shell", icon="home", shortcuts=["open"])
        with tempfile.TemporaryDirectory() as tmp:
            shell = Path(tmp)
            (shell / "core").mkdir()
            for entries in ([], [item, item], [item, dict(item, route="other")],
                            [dict(item, page="missing.qml")], [dict(item, page="../shell.qml")],
                            [dict(item, requires=["unknown"])]):
                (shell / "core/features.json").write_text(json.dumps(entries))
                with self.subTest(entries=entries), self.assertRaises(ValueError):
                    read_catalog(shell)

    def test_shortcut_guide_uses_distinct_actions(self):
        bindings = parse_hypr_lua(ROOT / "hypr/modules/keybinds.lua")
        names = {b["desc"] for b in bindings}
        self.assertTrue({"Radial wallpaper picker", "Screen ruler", "Select live crop", "Peek live crop"} <= names)
