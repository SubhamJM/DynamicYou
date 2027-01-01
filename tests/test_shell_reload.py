"""Prevent the Qt 6.12 reload crash when a panel owns its persisted state."""
from pathlib import Path
import unittest


class ShellReloadTests(unittest.TestCase):
    def test_placement_state_is_outside_panel_windows(self):
        base = Path(__file__).resolve().parents[1] / "quickshell"
        shell = (base / "shell.qml").read_text()
        for panel, key in (("Pocket", "pocket"), ("MediaMiniPlayer", "mediaMiniPlayer")):
            with self.subTest(panel=panel):
                folder = "features/music" if panel == "MediaMiniPlayer" else "modules"
                component = (base / folder / f"{panel}.qml").read_text()
                self.assertNotIn("PersistentProperties {", component)
                self.assertEqual(shell.count(f'reloadableId: "{key}"'), 1)
                self.assertRegex(shell, rf"DesktopModules\.{panel}\s*\{{\s*props:\s*\w+")
