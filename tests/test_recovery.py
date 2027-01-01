"""Exercise actual publication, startup, health checks and rollback with isolated homes."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from test_desktop_plan import ROOT, snapshot
sys.path.insert(0, str(ROOT / "scripts"))
import desktop_bootstrap
from desktop_checks import validate_lua, validate_qml

FAKE_QS = """#!/usr/bin/env python3
import os, sys
from pathlib import Path
home = Path.home()
args = sys.argv[1:]
if args == ["--version"]:
    print("Quickshell 0.3.2")
    sys.exit()
path = Path(args[args.index("-p") + 1])
if path.name == "runtime-check.qml":
    print("Runtime ready")
    sys.exit()
live = home / "running"
running = live.exists() and live.read_text() == str(path)
if args[0] == "ipc":
    if running:
        print("idle")
    sys.exit(0 if running else 1)
if args[0] == "kill":
    if running:
        live.unlink()
    sys.exit(0 if running else 1)
if os.getenv("GOOD") and str(path) != os.environ["GOOD"]:
    sys.exit(7)
live.write_text(str(path))
"""


@unittest.skipIf(os.geteuid() == 0, "installer requires a desktop user")
class RecoveryTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / ".local/bin"
        self.bin.mkdir(parents=True)
        self.config = self.home / ".config"
        self.qs = self.config / "quickshell"
        self.selector = self.config / "dynamic-you/current"
        self.history = self.home / ".local/state/dynamic-you/install-history/ownership.json"
        self.env = dict(HOME=str(self.home), PATH=f"{self.bin}:/usr/bin:/bin", LC_ALL="C.UTF-8")
        for name, contents in (("qs", FAKE_QS), ("fc-cache", "#!/bin/sh\nexit 0\n")):
            path = self.bin / name
            path.write_text(contents)
            path.chmod(0o755)
        self.qs.mkdir(parents=True)
        (self.qs / "shell.qml").write_text("legacy")
        (self.qs / "lucid").mkdir()
        (self.qs / "lucid/shell.qml").write_text("protected")

    def cli(self, *args, success=True):
        result = subprocess.run(args, cwd=self.home, env=self.env, text=True,
                                capture_output=True, timeout=35)
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return result.stdout

    def install(self, *args, **kwargs):
        return self.cli(ROOT / "install.sh", "--no-deps", *args, **kwargs)

    def baseline(self, live):
        self.install("--full", "--extras", "none", "--shell-scale", "1.2")
        old = self.qs / self.selector.read_text().strip()
        self.env["WAYLAND_DISPLAY"] = "fake"
        self.cli(self.bin / "dynamic-you", "start")
        self.assertNotIn("trial", json.loads(self.history.read_text()))
        if live:
            self.env["HYPRLAND_INSTANCE_SIGNATURE"] = "test"
        else:
            (self.home / "running").unlink()
        self.env["GOOD"] = str(old / "shell.qml")
        (old / "local-edit.qml").write_text("preserve me")
        return old

    def test_failed_handoff_and_failed_first_login(self):
        for live in (True, False):
            with self.subTest(live=live):
                old = self.baseline(live)
                before = snapshot(self.qs)
                session = self.config / "hypr"
                old_settings = (self.config / "dynamic-you/install.json").read_bytes()
                self.install("--update", "--no-pull", "--shell-scale", "1.4", success=not live)
                if not live:
                    self.assertNotEqual(self.qs / self.selector.read_text().strip(), old)
                    self.cli(self.bin / "dynamic-you", "start")
                self.assertEqual(self.qs / self.selector.read_text().strip(), old)
                self.assertEqual((self.home / "running").read_text(), str(old / "shell.qml"))
                self.assertEqual((self.config / "dynamic-you/install.json").read_bytes(), old_settings)
                self.assertEqual((self.config / "dynamic-you/shell-scale").read_text(), "1.20\n")
                self.assertTrue((session / "modules/keybinds.lua").is_file())
                self.assertGreater(len(list(old.parent.iterdir())), 1)
                after = snapshot(self.qs)
                for path in before:
                    if path != str(old.parent.relative_to(self.qs)):
                        self.assertEqual(before[path], after[path], path)
                self.env.pop("GOOD")
                self.env.pop("HYPRLAND_INSTANCE_SIGNATURE", None)

    def test_late_failure_protects_new_user_edits(self):
        old = self.baseline(False)
        self.install("--update", "--no-pull")
        keys = self.config / "hypr/modules/keybinds.lua"
        keys.write_text("-- edited after install")
        self.cli(self.bin / "dynamic-you", "start")
        self.assertEqual(keys.read_text(), "-- edited after install")
        self.assertEqual(self.qs / self.selector.read_text().strip(), old)

    def test_doctor_and_dry_run_preserve_home(self):
        self.install("--full", "--extras", "none")
        before = snapshot(self.home)
        report = json.loads(self.cli(ROOT / "install.sh", "--doctor", "--json"))
        self.assertTrue(any(item["route"] == "screenRuler" for item in report["features"]))
        self.assertIn("Validated candidate", self.install("--dry-run", "--update"))
        self.assertEqual(before, snapshot(self.home))
        palette = self.config / "active-theme/material.json"
        colors = json.loads(palette.read_text())
        colors["primary"] = "#1234567"
        palette.write_text(json.dumps(colors))
        (self.config / "hypr/modules/keybinds.lua").write_text('hl.bind("SUPER + R", hl.dsp.global("quickshell:unknownAction"))')
        report = json.loads(self.cli(ROOT / "install.sh", "--doctor", "--json", success=False))
        failures = [item for item in report["checks"] if item["status"] == "fail"]
        self.assertTrue({"Material palette", "Keybindings"} <= {i["name"] for i in failures})
        self.assertTrue(all(item["fix"] for item in failures))

    def test_bad_qml_and_lua(self):
        shell = self.home / "source"
        shutil.copytree(ROOT / "quickshell", shell, symlinks=True)
        (shell / "features/music/MusicModule.qml").write_text("import QtQuick\nItem { invalid: }")
        with self.assertRaisesRegex(ValueError, "QML validation"):
            validate_qml(shell)
        if shutil.which("luac"):
            lua = self.home / "session"
            shutil.copytree(ROOT / "hypr", lua)
            (lua / "modules/keybinds.lua").write_text("local = wrong")
            with self.assertRaisesRegex(ValueError, "Lua validation"):
                validate_lua(lua)

    def test_interrupted_download_never_activates(self):
        self.install("--shell-only")
        before = snapshot(self.home)
        code = """
import sys
from unittest.mock import patch
sys.path.insert(0, sys.argv.pop(1))
import install
with patch.object(install.bootstrap, 'system_snapshot', return_value={'packages': {}, 'services': {}}), \
     patch.object(install, 'install_deps', side_effect=KeyboardInterrupt):
    try:
        install.main()
    except KeyboardInterrupt:
        sys.exit(130)
"""
        result = subprocess.run([sys.executable, "-B", "-c", code, ROOT / "scripts", "--update", "--no-pull", "--deps"],
                                env=self.env, capture_output=True, cwd=self.home)
        self.assertEqual(result.returncode, 130, result.stderr)
        self.assertEqual(before, snapshot(self.home))

    def test_system_changes_are_separate(self):
        before = {"packages": {"kitty": "1"}, "services": {"bluetooth": "inactive"}}
        after = {"packages": {"kitty": "1", "bluez": "2"}, "services": {"bluetooth": "active"}}
        changes = desktop_bootstrap.system_changes(before, after)
        self.assertEqual(changes["packages"], ["bluez (absent → 2)"])
        self.assertEqual(changes["services"], ["bluetooth (inactive → active)"])
