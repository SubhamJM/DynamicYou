"""Exercise package and service orchestration without administrator access."""
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import install


class InstallerTests(unittest.TestCase):
    def test_dependency_install(self):
        for missing, packages in [
            (list(install.SKWD_TOOLS), ["skwd-deck-bin", "skwd-paper-bin"]),
            (["skwd-walld.service"], ["skwd-deck-bin"]),
            (["skwd-paper-v2"], ["skwd-paper-bin"]),
        ]:
            with (
                self.subTest(missing=missing),
                patch.object(install.bootstrap, "preflight"),
                patch.object(install.bootstrap, "validate_runtime"),
                patch.object(install, "skwd_missing", side_effect=[missing, []]),
                patch.object(install, "runtime_version", return_value=(0, 3, 2)),
                patch.object(install, "build_hyprglass"),
                patch.object(install, "package_installed", return_value=False),
                patch.object(install.shutil, "which", side_effect=lambda name: name),
                patch.object(Path, "exists", return_value=True),
                patch.object(install.runpy, "run_path", return_value={"find_charge_threshold_control": lambda: None}),
                patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as run,
            ):
                install.install_deps({"kde": False, "qt6ct": False}, None)
                commands = [call.args[0] for call in run.call_args_list]
                self.assertIn(["sudo", "-v"], commands)
                self.assertIn(["paru", "-S", "--noconfirm", *packages], commands)
                self.assertTrue(any(c[:3] == ["sudo", "pacman", "-S"] and "--noconfirm" in c for c in commands))

    def test_service_enable(self):
        for online in (True, False):
            with self.subTest(online=online), patch.object(subprocess, "run") as run:
                def response(cmd, **kwargs):
                    return subprocess.CompletedProcess(cmd, int(not online and "daemon-reload" in cmd))
                run.side_effect = response
                install.configure_services()
                flags = ["enable", "--now"] if online else ["--no-reload", "enable"]
                run.assert_any_call(["systemctl", "--user", *flags, "skwd-walld.service"], check=True)

    def test_hyprglass_rebuilds_on_missing_soname(self):
        with (
            patch.object(Path, "is_file", return_value=True),
            patch.object(Path, "read_text", return_value='{"hyprlandVersion": "0.57.2", "hyprgraphicsVersion": "0.9.0"}'),
            patch.object(install, "installed_pkg_version", return_value="0.9.0"),
            patch.object(install.shutil, "which", return_value="/usr/bin/ldd"),
            patch.object(
                subprocess,
                "run",
                return_value=subprocess.CompletedProcess(
                    ["ldd"], 0, stdout="\tlibhyprgraphics.so.7 => not found\n", stderr=""
                ),
            ),
        ):
            self.assertFalse(install.hyprglass_ready("0.57.2"))

        with (
            patch.object(Path, "is_file", return_value=True),
            patch.object(Path, "read_text", return_value='{"hyprlandVersion": "0.57.2", "hyprgraphicsVersion": "0.9.0"}'),
            patch.object(install, "installed_pkg_version", return_value="0.9.0"),
            patch.object(install.shutil, "which", return_value="/usr/bin/ldd"),
            patch.object(
                subprocess,
                "run",
                return_value=subprocess.CompletedProcess(
                    ["ldd"], 0, stdout="\tlibhyprgraphics.so.8 => /usr/lib/libhyprgraphics.so.8\n", stderr=""
                ),
            ),
        ):
            self.assertTrue(install.hyprglass_ready("0.57.2"))
