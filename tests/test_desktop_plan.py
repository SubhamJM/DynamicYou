"""Exercise the real installer entry point with disposable desktops, never sudo."""
import hashlib
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def snapshot(root):
    result = {}
    for path in root.rglob("*"):
        info = path.lstat()
        content = None
        if stat.S_ISLNK(info.st_mode):
            content = os.readlink(path)
        elif stat.S_ISREG(info.st_mode):
            content = hashlib.sha256(path.read_bytes()).hexdigest()
        result[str(path.relative_to(root))] = (info.st_mode, info.st_mtime_ns, content)
    return result


class DesktopPlanTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.home = Path(scratch.name)
        self.config = self.home / ".config"
        self.env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin", "LC_ALL": "C.UTF-8"}

    def write(self, path, text="existing"):
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_text(text)
        return path

    def cli(self, *args, success=True):
        before = snapshot(self.home)
        result = subprocess.run([ROOT / "install.sh", *args], env=self.env, cwd=self.home,
                                text=True, capture_output=True, timeout=10)
        self.assertEqual(before, snapshot(self.home), "Preview wrote to its test home")
        self.assertEqual(result.returncode == 0, success, result.stderr)
        return result.stdout

    def plan(self, *args):
        result = json.loads(self.cli("--json", *args))
        self.assertTrue(result["preview_only"])
        return result

    def test_fresh_home_and_manifest(self):
        report = self.plan("--deps", "--login", "sddm")
        self.assertEqual(report["profile"], "full")
        self.assertFalse(report["conflicts"])
        self.assertTrue(all(item["action"] == "add" for item in report["files"]))
        deps = report["dependencies"]
        self.assertTrue({"hyprland", "quickshell", "pipewire"}.issubset(deps["arch"]))
        self.assertTrue(any("skwd-walld" in unit for unit in deps["services"]))
        inventory = report["inventory"]
        self.assertIn("keybinds", inventory["hyprland_modules"])
        self.assertEqual(len(inventory["autostart"]), 1)
        self.assertIn("script startup.py", inventory["autostart"][0])
        self.assertIn("SUPER + ALT + R", inventory["features"]["ruler"]["shortcuts"])
        self.assertGreater(len(inventory["shortcuts"]), 100)
        for feature in inventory["features"].values():
            for key in ("owner", "executables", "settings", "verify", "packages"):
                self.assertTrue(feature[key])
            for path in feature["sources"]:
                self.assertTrue((ROOT / path).is_file(), path)
            self.assertTrue(set(feature["packages"]) <= set(deps["arch"] + deps["aur"]))
        self.assertEqual(inventory["issues"], [])
        catalog = {entry["route"]: entry for entry in inventory["routes"]}
        self.assertEqual(catalog["screenRuler"]["shortcuts"], ["screenRuler"])
        self.assertEqual(catalog["lens"]["requires"], ["translation"])
        self.assertEqual(catalog["cheatsheet"]["page"], "features/shortcuts/KeybindsModule.qml")
        self.assertEqual(len(deps["arch"]), len(set(deps["arch"])))

    def test_existing_shell_coexistence(self):
        qs = self.config / "quickshell"
        for name in ("shell.qml", "NotchConfig.qml", "lucid/shell.qml", "other/shell.qml",
                     "scripts/personal.sh", "lucidprefs/prefs.json", ".hidden"):
            self.write(qs / name).chmod(0o751)
        (qs / "external").symlink_to(self.home / "missing")
        self.write(self.config / "hypr/modules/keybinds.lua",
                   'hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd("private-command"))')
        self.write(self.config / "hypr/modules/autostart.lua", "quickshell")
        report = self.plan("--deps")
        self.assertEqual(report["profile"], "shell-only")
        self.assertFalse(report["dependencies"]["services"])
        self.assertNotIn("sddm", report["dependencies"]["arch"])
        self.assertNotIn("private-command", json.dumps(report))
        self.assertIn("SUPER + ALT + R", report["shared_keys"])
        self.assertEqual(report["different_bindings"], ["SUPER + ALT + R"])
        self.assertTrue(any("autostart" in entry for entry in report["conflicts"]))
        files = {Path(f["path"]): f["action"] for f in report["files"]}
        for child in qs.iterdir():
            self.assertEqual(files[child], "keep")
        self.assertEqual([p for p, action in files.items() if action == "add" and p.is_relative_to(qs)],
                         [qs / "dynamic-you/releases/<release-id>"])
        self.assertIn("shell-only", self.cli("--plan", "--no-deps"))

    def test_existing_hyprland_without_quickshell(self):
        path = self.config / "hypr/modules/keybinds.lua"
        self.write(path, (ROOT / "hypr/modules/keybinds.lua").read_text())
        plan = self.plan("--no-deps")
        self.assertEqual(plan["profile"], "shell-only")
        self.assertTrue(plan["shared_keys"])
        self.assertEqual(plan["different_bindings"], [])
        self.assertIn("quickshell/reload.sh", plan["inventory"]["path_review"])
        self.assertEqual(plan, self.plan("--no-deps"))

    def test_saved_choices_and_unreadable_settings(self):
        settings = self.config / "dynamic-you/install.json"
        self.write(settings, '{"integrations":{"qt6ct":true},"browserShortcut":"zen","private":"redacted"}')
        report = self.plan("--profile=full", "--deps")
        self.assertIn("qt6ct", report["dependencies"]["arch"])
        self.assertIn("zen-browser-bin", report["dependencies"]["aur"])
        self.assertNotIn("redacted", json.dumps(report))
        self.write(settings, "bad json")
        self.assertTrue(any("Unreadable settings" in msg for msg in self.plan()["conflicts"]))

    def test_xdg_prior_release_and_forced_full(self):
        for var in ("CONFIG", "BIN", "DATA", "STATE"):
            self.env[f"XDG_{var}_HOME"] = str(self.home / ("custom " + var))
        config = Path(self.env["XDG_CONFIG_HOME"])
        self.write(config / "quickshell/dynamic-you/releases/old/shell.qml")
        self.write(config / "dynamic-you/current", "old")
        self.write(config / "hypr/hyprland.lua")
        self.write(Path(self.env["XDG_BIN_HOME"]) / "dynamic-you")
        result = self.plan("--profile", "full", "--no-deps")
        self.assertEqual(result["profile"], "full")
        self.assertFalse(any(result["dependencies"].values()))
        self.assertNotIn(str(self.config), json.dumps(result))
        self.assertTrue(any("separate session" in msg for msg in result["conflicts"]))
        for var in ("BIN", "DATA", "STATE"):
            self.assertIn(self.env[f"XDG_{var}_HOME"], json.dumps(result["files"]))
        self.assertFalse(any(f["action"] == "add" and "/quickshell/" in f["path"] for f in result["files"]))

    def test_symlink_and_file_collisions(self):
        for relative in ("quickshell", "quickshell/dynamic-you"):
            for kind in ("directory-link", "dangling", "file"):
                with self.subTest(relative=relative, kind=kind):
                    path = self.config / relative
                    path.parent.mkdir(parents=True, exist_ok=True)
                    if kind == "file":
                        self.write(path)
                    else:
                        external = self.home / kind
                        if kind == "directory-link":
                            self.write(external / "foreign/shell.qml")
                        path.symlink_to(external)
                    plan = self.plan("--update", "--deps")
                    self.assertTrue(any("Cannot claim" in msg for msg in plan["conflicts"]))
                    self.assertNotIn("foreign", json.dumps(plan["files"]))
                    if relative == "quickshell":
                        self.assertFalse(any("/releases/" in p["path"] for p in plan["files"]))
                    else:
                        self.assertTrue(any("dynamic-you-2/releases/" in p["path"] for p in plan["files"]))
                    path.unlink()

    def test_no_package_service_git_or_helper_execution(self):
        marker = self.home / "unexpected"
        for command in ("sudo", "git", "pacman", "systemctl", "qs", "ldd", "hyprctl"):
            self.write(self.home / "bin" / command, f"#!/bin/sh\ntouch '{marker}'\nexit 1\n").chmod(0o755)
        self.env["PATH"] = str(self.home / "bin") + ":/usr/bin:/bin"
        self.write(self.home / ".local/share/dynamic-you/ocr-venv/bin/python",
                   f"#!/bin/sh\ntouch '{marker}'\n").chmod(0o755)
        self.cli("--profile=shell-only", "--update", "--deps")
        self.cli("--plan", "--update", "--deps")
        if os.geteuid() != 0:
            self.assertIn("no fetch", self.cli("--dry-run", "--update", "--deps"))
        self.cli("--plan", "--rollback", success=False)
        self.assertFalse(marker.exists())
