import os
from pathlib import Path
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import focus_profiles as profiles


def window(number, ws):
    return dict(address=hex(number), stableId=str(number), pid=number,
                workspace={"id":ws} if ws else {"name":"special:music"},
                initialClass="kitty", **{"class":"kitty"})


class Sessions(unittest.TestCase):
    def setUp(self):
        env = patch.dict(os.environ, HYPRLAND_INSTANCE_SIGNATURE="test")
        env.start()
        self.addCleanup(env.stop)

    def test_capture(self):
        class App:
            def should_show(self): return True
            def get_id(self): return "kitty.desktop"
            def get_startup_wm_class(self): return None
            def get_icon(self): return None
            def get_name(self): return "kitty"
        data = profiles.capture([window(2,5), window(1,1), window(3,None),
                                 dict(window(4,2), pinned=True)], [App()])
        self.assertEqual(data["skipped"], 2)
        self.assertEqual([r["ws"] for r in data["apps"]], [1,5])
        self.assertNotIn("title", data["apps"][0])

    @patch.object(profiles, "place")
    def test_assign(self, place):
        pending = {i: (dict(window="test/"+str(i), ws=i, name="kitty"),
                       {"kitty"}, None, set()) for i in (1,2,3)}
        windows = [window(4,None), window(2,1), window(5,3), window(6,1)]
        profiles.assign(pending, windows, set(), [])
        self.assertFalse(pending)
        self.assertEqual([(c.args[0]["pid"], c.args[1]) for c in place.call_args_list],
                         [(2,2), (6,1), (5,3)])

    @patch.object(profiles, "place")
    def test_old_profile(self, place):
        pending = {0: (dict(ws=3,name="kitty"), {"kitty"}, None, set())}
        profiles.assign(pending, [window(1,1)], set(), [])
        place.assert_called_once_with(window(1,1),3)
