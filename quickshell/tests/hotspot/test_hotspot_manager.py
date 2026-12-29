"""No live network, credentials or device changes."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import hotspot_manager as manager


class HotspotTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.enterContext(patch.object(manager, "CONFIG", Path(temp.name) / "hotspot.json"))
        self.enterContext(patch.object(manager.shutil, "which", return_value="/mock"))
        self.enterContext(patch.object(manager, "profile_uuid", return_value="example"))
        self.interface = self.enterContext(patch.object(manager, "active_interface", return_value=None))
        self.run_cmd = self.enterContext(patch.object(manager.subprocess, "run", side_effect=AssertionError))

    def test_old_config_and_band_survive_quick_toggle(self):
        manager.CONFIG.write_text('{"ssid":"Example","password":"example-key"}')
        self.assertFalse(manager.run("status", None)["compatible"])
        self.assertTrue(manager.run("set-band", None)["compatible"])
        with patch.object(manager, "start", return_value="example") as start:
            manager.run("toggle", None)
            start.assert_called_once_with("example", "Example", "example-key", True)
        self.assertEqual(manager.CONFIG.stat().st_mode & 0o777, 0o600)

    def test_active_band_guard_and_stop(self):
        manager.save_config("Example", "example-key")
        self.interface.return_value = "wifi0"
        with self.assertRaisesRegex(RuntimeError, "Stop sharing"):
            manager.run("set-band", None)
        self.interface.side_effect = ["wifi0", None]
        with patch.object(manager, "nmcli") as nmcli:
            self.assertFalse(manager.run("stop", None)["active"])
            nmcli.assert_called_once_with("connection", "down", "uuid", "example")

    def test_live_stations_only(self):
        manager.save_config("Example", "example-key")
        self.interface.return_value = "wifi0"
        self.run_cmd.side_effect = [
            subprocess.CompletedProcess([], 0, "Station 02:01:02:03:04:05 (on wifi0)\n\tsignal: -52 dBm\n"
                                               "Station 02:01:02:03:04:06 (on wifi0)\n"),
            subprocess.CompletedProcess([], 0, '[{"lladdr":"02:01:02:03:04:05","dst":"192.0.2.1"},'
                                               '{"lladdr":"02:01:02:03:04:ff","dst":"192.0.2.2"}]'),
        ]
        info = manager.run("status", None)
        self.assertEqual(info["clients"], 2)
        self.assertEqual(info["devices"][0]["signal"], -52)
        self.assertEqual([peer["ip"] for peer in info["devices"]], ["192.0.2.1", ""])

    def test_missing_station_data_is_not_zero(self):
        self.run_cmd.side_effect = [PermissionError(), subprocess.CompletedProcess([], 0, "")]
        self.assertIsNone(manager.clients("wifi0"))
        self.assertEqual(manager.clients("wifi0"), [])

    def test_save_preserves_band_and_validates_utf8(self):
        manager.save_config("Example", "example-key", True)
        with patch.object(manager, "update_credentials") as update:
            manager.run("set-config", ("Updated", "another-key"))
            update.assert_called_once_with("example", "Updated", "another-key")
            with self.assertRaises(ValueError):
                manager.run("set-config", ("界" * 11, "another-key"))
        self.assertEqual(manager.load_config("example"), ("Updated", "another-key", True))


if __name__ == "__main__":
    unittest.main()
