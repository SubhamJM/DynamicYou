"""Test terminal startup without opening a window or reading user dotfiles."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from test_desktop_plan import ROOT


class TerminalTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.config = self.home / "config with spaces"
        self.theme = self.config / "active-theme"
        self.theme.mkdir(parents=True)
        self.env = dict(HOME=str(self.home), XDG_CONFIG_HOME=str(self.config), TERM="xterm-kitty",
                        PATH=f"{self.home}:/usr/bin:/bin", LC_ALL="C.UTF-8")

    @unittest.skipUnless(shutil.which("zsh"), "requires Zsh")
    def test_shell_startup(self):
        shutil.copy(ROOT / "zsh/zshrc", self.home / ".zshrc")
        shutil.copytree(ROOT / "zsh/dynamic-you", self.config / "zsh/dynamic-you")
        (self.config / "zsh/local.zsh").write_text('alias localtest=true\n')
        (self.theme / "starship.toml").touch()
        stub = self.home / "starship"
        stub.write_text("#!/bin/sh\necho '(( ++prompt_count ))'\n")
        stub.chmod(0o700)
        def shell(*argv):
            return subprocess.check_output(["zsh", *argv], cwd=self.home, text=True,
                                           env=self.env, stderr=subprocess.STDOUT)
        self.assertEqual(shell("-c", "source ~/.zshrc"), "")
        check = 'print -r -- "$prompt_count $STARSHIP_CONFIG $aliases[localtest]"; whence -w yy'
        self.assertEqual(shell("-ic", check), f"1 {self.theme}/starship.toml true\nyy: function\n")

    @unittest.skipUnless(shutil.which("kitty"), "requires Kitty")
    def test_palette_switch_and_override(self):
        kitty = self.config / "kitty"
        shutil.copytree(ROOT / "kitty", kitty)
        config = kitty / "kitty.conf"
        def settings():
            code = ("from kitty.config import load_config; import sys; bad=[]; "
                    "opts=load_config(sys.argv[1],accumulate_bad_lines=bad); "
                    "assert not bad,bad; print(int(opts.background),opts.font_size,opts.scrollback_lines)")
            return subprocess.check_output(["kitty", "+runpy", code, config], env=self.env, text=True).strip()
        for color in ("0e1715", "192840", "0e1715"):
            (self.theme / "kitty-colors.conf").write_text(f"background #{color}\n")
            self.assertEqual(settings(), f"{int(color,16)} 13.0 10000")
        (kitty / "local.conf").write_text("font_size 15\n")
        self.assertEqual(settings(), f"{int('0e1715',16)} 15.0 10000")

    @unittest.skipUnless(shutil.which("zsh") and shutil.which("kitty"), "requires Kitty and Zsh")
    def test_studio_editor(self):
        shutil.copy(ROOT / "zsh/zshrc", self.home / ".zshrc")
        shutil.copytree(ROOT / "zsh/dynamic-you", self.config / "zsh/dynamic-you")
        kitty = self.config / "kitty"
        shutil.copytree(ROOT / "kitty", kitty)
        editor = kitty / "dynamic-you/editor.py"
        selected = editor.with_name("selected.conf")
        env = dict(self.env, QT_QPA_PLATFORM="offscreen")
        defaults = json.loads(subprocess.check_output(["python3", editor], env=env))["defaults"]
        original = selected.read_bytes()
        for field, value in [("size", 99), ("trail", 1), ("cursor", "beam\ninclude bad")]:
            result = subprocess.run(["python3", editor, json.dumps(dict(defaults, **{field: value}))],
                                    capture_output=True, env=env)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(selected.read_bytes(), original)
        custom = dict(defaults, cursor="block", padding=17, size=16, opacity=90, trail=True, alerts=True)
        subprocess.check_output(["python3", editor, json.dumps(custom)], env=env)
        self.assertIn("cursor_shape block", selected.read_text())
        self.assertIn("notify_on_cmd_finish unfocused 15", selected.read_text())
        self.assertNotIn("%c", selected.read_text())
        code = ("from kitty.config import load_config; import sys; bad=[]; "
                "o=load_config(sys.argv[1],accumulate_bad_lines=bad); assert not bad,bad; "
                "print(o.window_padding_width.left, o.background_opacity, o.font_size)")
        result = subprocess.check_output(["kitty", "+runpy", code, kitty / "kitty.conf"], env=env, text=True)
        self.assertEqual(result.strip(), "17.0 0.9 16.0")
        subprocess.check_output(["python3", editor, json.dumps(defaults)], env=env)
        self.assertEqual(selected.read_bytes(), original)
        script = 'whence termstyle && exit 1; for COLUMNS in 96 40 96; do _dy_prompt_width; print ${STARSHIP_CONFIG:t}; done'
        result = subprocess.check_output(["zsh", "-ic", script], env=env, text=True)
        self.assertEqual(result.splitlines(), ["studio.toml", "compact.toml", "studio.toml"])

    @unittest.skipUnless(shutil.which("kitty") and shutil.which("starship"), "requires Kitty and Starship")
    def test_material_prompt_accents(self):
        kitty = self.config / "kitty"
        shutil.copytree(ROOT / "kitty", kitty)
        code = ("from kitty.config import load_config; import sys; o=load_config(sys.argv[1]); "
                "print(int(o.color153), int(o.color146), int(o.color2))")
        (self.theme / "kitty-colors.conf").write_text("color2 #a8c4aa\n")
        for primary, secondary in [("ffb3b6", "e6bdbe"), ("76cfa6", "87bdaa")]:
            (self.theme / "material.json").write_text(json.dumps(
                dict(primary="#" + primary, secondary="#" + secondary)))
            out = subprocess.check_output(["kitty", "+runpy", code, kitty / "kitty.conf"], env=self.env)
            self.assertEqual(list(map(int, out.split())), [int(primary, 16), int(secondary, 16), 0xa8c4aa])
        for layout in ("studio", "compact"):
            env = dict(self.env, STARSHIP_SHELL="unknown",
                       STARSHIP_CONFIG=str(ROOT / "zsh/dynamic-you/prompts" / (layout + ".toml")))
            out = subprocess.check_output(["starship", "prompt"], cwd=self.home, env=env)
            self.assertEqual(out.count(b"38;5;153m"), 2)

    @unittest.skipUnless(shutil.which("starship"), "requires Starship")
    def test_remote_prompt_and_failure(self):
        for style in ("studio", "compact"):
            config = ROOT / "zsh/dynamic-you/prompts" / f"{style}.toml"
            env = dict(self.env, STARSHIP_CONFIG=str(config), SSH_CONNECTION="test")
            run = subprocess.run(["starship", "prompt", "-s", "17", "-w", "80", "-d", "4100"],
                                 cwd=self.home, text=True, capture_output=True, check=True, env=env)
            self.assertEqual(run.stderr, "")
            self.assertIn("17", run.stdout)
            self.assertIn(os.uname().nodename.split(".")[0], run.stdout)
            self.assertEqual("4s" in run.stdout, style == "studio")
