from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
from more_shortcuts import parse_hypr_lua, shortcuts


class Shortcuts(unittest.TestCase):
    def test_rebind_and_remove(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/"keybinds.lua"
            live = [dict(key="V", modmask=64, dispatcher="HL.Dispatcher(global)", arg="17")]
            for key in ("V", "C"):
                path.write_text(f'local mainMod = "SUPER"\nhl.bind(mainMod .. " + {key}", hl.dsp.global("quickshell:toggleClipboardNotch"))')
                config = parse_hypr_lua(path)
                live[0]["key"] = key
                self.assertEqual(shortcuts(config, live), {"toggleClipboardNotch":["Super + "+key]})
                self.assertFalse(shortcuts(config, []))
            live[0]["dispatcher"] = "HL.Dispatcher(exec_cmd)"
            self.assertFalse(shortcuts(config, live))

    def test_ipc_and_aliases(self):
        live = [dict(key="D", modmask=65, dispatcher="exec", arg="qs ipc call notch switchMode developer"),
                dict(key="L", modmask=72, dispatcher="global", arg="quickshell:toggleLockscreenNotch"),
                dict(key="L", modmask=65, dispatcher="global", arg="quickshell:toggleLockscreenNotch")]
        self.assertEqual(shortcuts([], live), {"developer":["Super + Shift + D"],
            "toggleLockscreenNotch":["Super + Alt + L","Super + Shift + L"]})
