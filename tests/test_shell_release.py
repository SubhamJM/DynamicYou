"""Exercise real release staging and rollback with an isolated XDG home."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from test_desktop_plan import ROOT, snapshot

sys.path.insert(0, str(ROOT / "scripts"))
from shell_release import fingerprint, publish_new


@unittest.skipIf(os.geteuid() == 0, "installer requires a desktop user")
class ShellReleaseTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.config = self.home / "config with spaces"
        self.qs = self.config / "quickshell"
        self.bin = self.home / "local bin"
        self.bin.mkdir()
        self.state = self.home / "state"
        self.env = dict(HOME=str(self.home), XDG_CONFIG_HOME=str(self.config), XDG_STATE_HOME=str(self.state),
                        XDG_DATA_HOME=str(self.home / "data"), XDG_BIN_HOME=str(self.bin),
                        XDG_CACHE_HOME=str(self.home / "cache"), PATH=f"{self.bin}:/usr/bin:/bin")
        self.write(self.bin / "fc-cache", "#!/bin/sh\nexit 0\n").chmod(0o755)
        self.launch = self.bin / "dynamic-you"
        self.current = self.config / "dynamic-you/current"

    def write(self, path, data="sentinel"):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(data)
        return path

    def run_command(self, *cmd, success=True):
        proc = subprocess.run(cmd, cwd=self.home, env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(proc.returncode == 0, success, proc.stderr + proc.stdout)
        return proc.stdout + proc.stderr

    def install(self, *args, **options):
        return self.run_command(ROOT / "install.sh", "--no-deps", *args, **options)

    def selected(self):
        return Path(self.run_command(self.launch, "path").strip())

    def test_add_update_reuse_edit_rollback_and_scoping(self):
        for child in ("shell.qml", "other/shell.qml", "lucid/shell.qml", "scripts/extra.sh", "hotspot.json"):
            self.write(self.qs / child).chmod(0o751)
        (self.qs / "qs").symlink_to(".")
        self.write(self.qs / "lucidprefs/prefs.json", '{"dockStyle":"custom"}')
        self.write(self.qs / "lucidprefs/widgets.json", '{"version":42}')
        self.write(self.config / "hypr/hyprland.lua")
        original = snapshot(self.qs)
        self.install("--import-settings")
        first = self.selected()
        self.assertEqual(first.parent, self.qs / "dynamic-you/releases")
        self.assertFalse((first / "hotspot.json").exists())
        self.assertFalse((first / "lucidprefs/prefs.json").exists())
        self.assertEqual(json.loads((self.current.parent / "widgets.json").read_text()), {"version": 42})
        prefs = self.current.parent / "prefs.json"
        self.assertIn("custom", prefs.read_text())
        prefs.write_text('{"dockStyle":"mine"}')
        installed = snapshot(first)
        digest = fingerprint(first)
        self.install("--update", "--no-pull", "--import-settings")
        self.assertEqual(self.selected(), first)
        self.assertEqual(snapshot(first), installed)
        self.assertIn("mine", prefs.read_text())
        self.write(first / "custom.qml")
        edited = snapshot(first)
        self.install("--update", "--no-pull")
        second = self.selected()
        self.assertNotEqual(first, second)
        self.assertEqual(snapshot(first), edited)
        self.assertEqual(fingerprint(second), digest)

        # A fake qs records exact argv. No connection to the actual desktop.
        self.write(self.bin / "qs", """#!/usr/bin/env python3
import json, sys, os
with open(os.environ["HOME"]+"/calls", "a") as f:
    print(json.dumps(sys.argv[1:]), file=f)
if sys.argv[1] == "list": print("[]")
""").chmod(0o755)
        for args in (("start",), ("ipc", "call", "notch", "reloadShell"), ("reload",), ("restart",), ("stop",)):
            self.run_command(self.launch, *args)
        calls = [json.loads(line) for line in (self.home / "calls").read_text().splitlines()]
        self.assertTrue(any(c[0] == "ipc" for c in calls))
        self.assertTrue(any(c[0] == "kill" for c in calls))
        for call in calls:
            if call[0] != "list":
                self.assertEqual(call[call.index("-p") + 1], str(second / "shell.qml"))
        self.install("--rollback", "--yes")
        self.assertEqual(self.selected(), first)
        self.assertTrue(second.is_dir())
        self.assertEqual(snapshot(first), edited)
        self.assertEqual((self.config / "hypr/hyprland.lua").read_text(), "sentinel")
        after = snapshot(self.qs)
        self.assertEqual({k: after[k] for k in original}, original)

    def test_foreign_namespace_and_release_link(self):
        foreign = self.home / "other"
        self.write(foreign / "shell.qml")
        self.qs.mkdir(parents=True)
        (self.qs / "dynamic-you").symlink_to(foreign)
        self.write(self.qs / "dynamic-you-2/other.qml")
        original = snapshot(foreign)
        self.install("--shell-only")
        first = self.selected()
        self.assertEqual(first.parent.parent.name, "dynamic-you-3")
        (first / "unrelated-link").symlink_to(foreign)
        self.install("--shell-only")
        self.assertNotEqual(first, self.selected())
        self.assertEqual(snapshot(foreign), original)
        self.assertEqual((self.qs / "dynamic-you").readlink(), foreign)
        self.assertEqual((first / "unrelated-link").readlink(), foreign)

    def test_linked_root_and_legacy_rollback_are_blocked(self):
        foreign = self.home / "other"
        self.write(foreign / "shell.qml")
        self.config.mkdir()
        self.qs.symlink_to(foreign)
        before = snapshot(self.home)
        self.install("--shell-only", success=False)
        self.assertEqual(before, snapshot(self.home))
        self.qs.unlink()
        self.write(self.qs / "shell.qml")
        self.write(self.state / "dynamic-you/install-backups/install-old/manifest.json",
                   json.dumps(dict(status="complete", paths={str(self.qs): None})))
        self.install("--rollback", "install-old", "--yes", success=False)
        self.assertEqual((self.qs / "shell.qml").read_text(), "sentinel")

    def test_failed_update_and_foreign_selector(self):
        self.install("--shell-only")
        old = self.selected()
        self.write(old / "local-edit.qml")
        snapshot_before = snapshot(old)
        # Force a new publication, then fail in staging before activation.
        self.write(self.bin / "Hyprland", "#!/bin/sh\nexit 1\n").chmod(0o755)
        self.assertIn("failed validation", self.install("--full", "--update", "--no-pull", success=False))
        self.assertEqual(self.selected(), old)
        self.assertEqual(snapshot(old), snapshot_before)
        self.assertFalse((self.config / "hypr").exists())
        self.assertIn("shell-only", self.install("--dry-run"))
        foreign = self.qs / "dynamic-you-5/releases/12345678901234567890"
        self.write(foreign / "shell.qml")
        self.current.write_text(str(foreign.relative_to(self.qs)))
        self.assertIn("installer history", self.run_command(self.launch, "stop", success=False))

    def test_no_clobber_and_launcher_collision(self):
        self.write(self.launch)
        self.install("--shell-only", success=False)
        self.assertFalse(self.qs.exists())
        self.assertEqual(self.launch.read_text(), "sentinel")
        src = self.home / "src"
        dest = self.home / "empty"
        src.mkdir()
        dest.mkdir()
        with self.assertRaises(FileExistsError):
            publish_new(src, dest)
        self.assertTrue(src.exists())

    def test_full_desktop_and_recovery(self):
        self.write(self.bin / "fc-cache", "#!/bin/sh\nexit 0\n").chmod(0o755)
        self.install()
        rel = self.selected()
        self.assertTrue((self.home / ".zshrc").is_file())
        self.assertTrue((self.config / "zsh/dynamic-you/prompt.zsh").is_file())
        self.assertTrue((self.config / "kitty/dynamic-you/appearance.conf").is_file())
        startup = (self.config / "hypr/modules/autostart.lua").read_text()
        keys = (self.config / "hypr/modules/keybinds.lua").read_text()
        self.assertIn("script screenshot.sh", keys)
        self.assertNotIn(".config/hypr/scripts", keys)
        self.assertIn("dynamic-you", startup)
        self.assertNotIn("/quickshell/scripts", startup)
        self.assertIn("dynamic-you/prefs.json", (rel / "Prefs.qml").read_text())
        self.assertIn("dynamic-you/widgets.json", (rel / "modules/widgets/WidgetStore.qml").read_text())
        self.assertIn('Quickshell.shellPath("scripts")', (rel / "NotchConfig.qml").read_text())
        self.assertFalse((rel / "scripts/__pycache__").exists())
        before = snapshot(rel)
        self.install("--rollback", "--yes")
        self.assertFalse((self.home / ".zshrc").exists())
        self.assertFalse((self.config / "zsh/dynamic-you").exists())
        self.assertFalse(self.current.exists())
        self.assertEqual(before, snapshot(rel))

    def test_terminal_choice_survives_update(self):
        self.install("--full", "--terminal", "keep", "--extras", "none")
        self.install("--update", "--no-pull")
        self.assertFalse((self.config / "kitty").exists())
        self.assertFalse((self.home / ".zshrc").exists())
        self.assertFalse((self.config / "zsh/dynamic-you").exists())
        self.install("--update", "--no-pull", "--terminal", "studio")
        selected = self.config / "kitty/dynamic-you/selected.conf"
        self.assertTrue(selected.is_file())
        local = self.write(self.config / "kitty/local.conf", "font_size 16\n")
        zsh = self.write(self.config / "zsh/local.zsh", "alias hello=true\n")
        before = snapshot(self.config / "kitty")
        self.install("--update", "--no-pull")
        self.assertEqual(before, snapshot(self.config / "kitty"))
        self.install("--rollback", "--yes")
        self.assertEqual(local.read_text(), "font_size 16\n")
        self.assertEqual(zsh.read_text(), "alias hello=true\n")
