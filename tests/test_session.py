"""No system changes. Exercise the installer and session launcher under temporary XDG roots."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

from test_desktop_plan import ROOT, snapshot

sys.path.insert(0, str(ROOT / "scripts"))
sys.path.insert(0, str(ROOT / "session"))
import desktop_bootstrap as host
import install
import startup


@unittest.skipIf(os.geteuid() == 0, "installer requires a desktop user")
class SessionTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.config = self.home / "custom config"
        self.bin = self.home / "local bin"
        self.bin.mkdir()
        self.env = dict(HOME=str(self.home), XDG_BIN_HOME=str(self.bin), XDG_CONFIG_HOME=str(self.config),
                        LC_ALL="C.UTF-8", PATH=f"{self.bin}:/usr/bin:/bin")
        self.stub("fc-cache", "exit 0")

    def stub(self, name, body):
        path = self.bin / name
        path.write_text("#!/bin/sh\n" + body)
        path.chmod(0o755)

    def cli(self, *args, success=True):
        result = subprocess.run([ROOT / "install.sh", "--no-deps", *args], cwd=self.home,
                                env=self.env, text=True, capture_output=True, timeout=35)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_parallel_session_and_updates(self):
        for name in ("hypr/modules/keybinds.lua", "hypr/modules/monitors.lua", "hypr/modules/autostart.lua",
                     "hypr/hyprland.conf", "kitty/kitty.conf", "gtk-3.0/gtk.css", "scripts/lock-screen.sh",
                     "quickshell/lucid/shell.qml", "quickshell/shell.qml"):
            file = self.config / name
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text("untouched")
        originals = snapshot(self.config)
        self.cli("--full", "--theme", "Verdant", "--extras", "none")
        session = self.config / "dynamic-you/hypr"
        current = self.config / "dynamic-you/current"
        release = self.config / "quickshell" / current.read_text().strip()
        self.assertEqual((self.config / "active-theme/theme-name.txt").read_text().strip(), "Verdant")
        self.assertTrue((self.config / "active-theme/current-wallpaper").is_file())
        self.assertTrue((release / "scripts/startup.py").is_file())
        self.assertIn('script startup.py', (session / "modules/autostart.lua").read_text())
        self.assertIn("DYNAMIC_YOU_HYPR_DIR", (release / "scripts/keybinds_parser.py").read_text())
        self.assertNotIn("wl-paste", (session / "modules/autostart.lua").read_text())
        self.stub("start-hyprland", 'printf "%s\\n" "$@" "$DYNAMIC_YOU_HYPR_DIR"')
        for name in ("keybinds", "monitors", "autostart"):
            with (session / f"modules/{name}.lua").open("a") as stream:
                stream.write("\n-- local addition\n")
        for _ in range(2):
            self.cli("--update", "--no-pull")
            self.assertEqual(release, self.config / "quickshell" / current.read_text().strip())
            cmd = subprocess.check_output([self.bin / "dynamic-you", "session"], text=True, env=self.env)
            self.assertEqual(cmd.splitlines(), ["--", "-c", str(session / "hyprland.lua"), str(session)])
            for name in ("keybinds", "monitors", "autostart"):
                self.assertIn("-- local addition", (session / f"modules/{name}.lua").read_text())
        after = snapshot(self.config)
        # Adding a single release namespace changes the parent directory mtime.
        self.assertEqual(originals["quickshell"][0], after["quickshell"][0])
        for name, info in originals.items():
            if name != "quickshell":
                self.assertEqual(info, after[name], name)
        self.assertFalse((self.home / ".zshrc").exists())

    def test_existing_session_collision(self):
        target = self.config / "dynamic-you/hypr"
        target.mkdir(parents=True)
        (target / "hyprland.lua").write_text("foreign")
        before = snapshot(self.home)
        self.assertIn("unmanaged session", self.cli("--separate-session", success=False))
        self.assertEqual(before, snapshot(self.home))

    def test_preview_minimal_session(self):
        before = snapshot(self.home)
        result = subprocess.check_output([ROOT / "install.sh", "--plan", "--deps", "--separate-session",
                                          "--extras", "none", "--ocr-languages", "kor,jpn", "--json"],
                                         env=self.env, text=True)
        self.assertEqual(before, snapshot(self.home))
        plan = json.loads(result)
        self.assertEqual(plan["session"]["path"], str(self.config / "dynamic-you/hypr"))
        deps = plan["dependencies"]
        self.assertFalse(deps["aur"])
        self.assertTrue({"tesseract-data-kor", "tesseract-data-jpn", "kitty"} <= set(deps["arch"]))
        self.assertFalse({"kdeconnect", "sddm"} & set(deps["arch"]))
        self.assertIn("suffixes", self.cli("--ocr-languages", "kor,invalid!", success=False))


class StartupTests(unittest.TestCase):
    def test_once_per_login_without_a_user_bus(self):
        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, {
            "XDG_RUNTIME_DIR": tmp, "XDG_CONFIG_HOME": tmp, "WAYLAND_DISPLAY": "wayland-1",
            "DYNAMIC_YOU_HYPR_DIR": str(Path(tmp) / "hypr")}), patch.object(
                startup, "active_processes", return_value=[]), patch.object(
                startup, "run", return_value=False), patch.object(startup, "spawn") as spawn, patch.object(
                startup.shutil, "which", side_effect=lambda cmd: cmd):
            (Path(tmp) / "dynamic-you").mkdir()
            (Path(tmp) / "dynamic-you/install.json").write_text('{"extras":[]}')
            for instance in ("first", "second"):
                os.environ["HYPRLAND_INSTANCE_SIGNATURE"] = instance
                startup.main()
                startup.main()
            calls = [call.args for call in spawn.call_args_list]
            self.assertEqual(calls.count((startup.LAUNCH, "start")), 2)
            for kind in ("image", "text"):
                self.assertEqual(sum(cmd[:3] == ("wl-paste", "--type", kind) for cmd in calls), 2)
            self.assertEqual(sum(cmd[0] == "hypridle" for cmd in calls), 2)

    def test_keep_existing_watchers(self):
        existing = [("qs", []), ("hypridle", []), ("wl-paste", [b"--watch", b"--type", b"text"])]
        with patch.object(startup, "active_processes", return_value=existing), patch.object(startup, "run"), \
             patch.object(startup, "spawn") as spawn, patch.object(startup.shutil, "which", return_value=True):
            startup.start_services({}, Path("/example"))
        calls = [call.args for call in spawn.call_args_list]
        self.assertEqual([cmd[2] for cmd in calls if cmd[0] == "wl-paste"], ["image"])
        self.assertFalse(any(cmd[0] in ("hypridle", startup.LAUNCH) for cmd in calls))

    def test_optional_install_failure_keeps_session(self):
        def run(cmd, **kwargs):
            if "kdeconnect" in cmd or cmd[0] == "paru":
                raise subprocess.CalledProcessError(1, cmd)
            return subprocess.CompletedProcess(cmd, 0)
        with patch.object(host, "preflight"), patch.object(host, "validate_runtime") as verify, \
             patch.object(host, "service_present", return_value=True), patch.object(host, "hardware", return_value=False), \
             patch.object(install, "package_installed", side_effect=lambda p: p not in ("kitty", "kdeconnect")), \
             patch.object(install, "runtime_version", return_value=(0, 3, 2)), \
             patch.object(install, "skwd_missing", return_value=["skwd-walld"]), \
             patch.object(install, "ensure_aur_helper", return_value="paru"), patch.object(subprocess, "run", side_effect=run) as proc:
            install.install_deps({"kde": False, "qt6ct": False}, None, extras={"kdeconnect", "skwd"})
            verify.assert_called_once_with(True)
            cmds = [c.args[0] for c in proc.call_args_list]
            self.assertTrue(any("kitty" in c and "kdeconnect" not in c and c[:2] == ["sudo", "pacman"] for c in cmds))

    def test_preserve_login_manager_and_never_start_sddm_mid_session(self):
        with patch.object(host, "install_login_files") as menu, patch.object(host, "service_present", return_value=False), \
             patch.object(host.os.path, "lexists", side_effect=[True, False]), patch.object(subprocess, "run") as run:
            host.login_menu("tty")
            menu.assert_not_called()
            host.login_menu("sddm")
            run.assert_not_called()
            host.login_menu("sddm")
            self.assertEqual(menu.call_count, 2)
            self.assertEqual(run.call_args.args[0], ["sudo", "systemctl", "enable", "sddm.service"])

    def test_full_disk_prevents_package_install(self):
        with patch.object(host.shutil, "which", return_value=True), patch.object(Path, "is_file", return_value=True), \
             patch.object(host.shutil, "disk_usage") as usage, patch.object(subprocess, "run") as run:
            usage.return_value.free = 1
            with self.assertRaisesRegex(ValueError, "Insufficient space"):
                install.install_deps({}, None)
            run.assert_not_called()

    def test_providers_and_hardware(self):
        with patch.object(host, "service_present", return_value=True), patch.object(
                host, "hardware", return_value=False), patch.object(subprocess, "run") as run:
            install.configure_services(set())
            run.assert_not_called()
