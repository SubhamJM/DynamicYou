import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import developer_dashboard as dashboard


class Dashboard(unittest.TestCase):
    def test_git(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            repo = home / "Projects/git/example project"
            repo.mkdir(parents=True)
            def git(*args):
                subprocess.run(["git", "-c", "core.hooksPath=/dev/null", "-C", str(repo),
                                *args], check=True, stdout=subprocess.DEVNULL)
            git("init", "-b", "example")
            self.assertEqual(dashboard.projects(home), [repo])
            self.assertEqual(dashboard.status(repo)["changes"], 0)
            (repo/"file").write_text("abc")
            git("add", "file")
            (repo/"file").write_text("abcd")
            (repo/"other").touch()
            row = dashboard.status(repo)
            self.assertEqual(row["branch"], "example")
            self.assertEqual((row["changes"], row["staged"], row["unstaged"], row["untracked"]),
                             (2, 1, 1, 1))
            self.assertEqual(dashboard.status(home)["changes"], -1)

    def test_listeners(self):
        result = dashboard.listeners('''LISTEN 0 128 *:22 *:*
LISTEN 0 128 [::1]:8500 [::]:* users:(("python3",pid=12345678,fd=87))
LISTEN 0 128 127.0.0.1:6463 0.0.0.0:* users:(("discord",pid=23456789,fd=23))
''')
        self.assertEqual([r["port"] for r in result], [8500,22,6463])
        self.assertEqual(result[0]["host"], "[::1]")
        self.assertEqual(dashboard.listeners(""), [])

    def test_history_merge_and_preview(self):
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp)
            def git(*args):
                subprocess.run(["git", "-C", tmp, "-c", "core.hooksPath=/dev/null",
                                "-c", "user.name=Test", "-c", "user.email=a@example.org",
                                "-c", "commit.gpgsign=false", *args], check=True,
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            git("init", "-b", "main")
            name = "sample [1].txt"
            file = repo/name
            file.write_text("one\n")
            git("add", ".")
            git("commit", "-m", "First")
            git("checkout", "-b", "topic")
            file.write_text("two\n")
            git("commit", "-am", "Topic")
            git("checkout", "main")
            (repo/"other").touch()
            git("add", ".")
            git("commit", "-m", "Other")
            git("merge", "topic", "-m", "Merge", "-m", "Full message")
            rows = dashboard.history(repo)["rows"]
            self.assertEqual(len(rows[0]["edges"]), 2)
            oid = rows[0]["oid"]
            detail = dashboard.commit(repo, oid)
            self.assertEqual(detail["message"], "Merge\n\nFull message")
            self.assertEqual(detail["files"][0]["name"], name)
            self.assertIn("+two", dashboard.preview(repo, oid, name)["lines"])
            file.write_text("three\n")
            git("add", ".")
            file.write_text("four\n")
            self.assertEqual(dashboard.status(repo)["files"][0]["name"], name)
            diff = dashboard.preview(repo, "", name)["lines"]
            self.assertIn("+three", diff)
            self.assertIn("+four", diff)

    def test_workspace(self):
        from unittest.mock import patch
        launches = []

        def capture(args, **opts):
            launches.append((args, opts["cwd"], opts["stdin"].read().decode()))

        with tempfile.TemporaryDirectory() as tmp, patch.object(dashboard.subprocess, "Popen", capture), \
                patch.object(dashboard.shutil, "which", return_value="/usr/bin/nvim"):
            for name, mode, count in [("app with spaces", "workspace", 2), ("project $HOME", "extra", 3)]:
                folder = Path(tmp) / name
                folder.mkdir()
                dashboard.open_terminal(mode, folder)
                args, cwd, session = launches[-1]
                self.assertEqual(cwd, folder)
                self.assertEqual(args, ["kitty", "--directory", str(folder), "--session", "-"])
                self.assertNotIn(name, session)
                self.assertEqual(session.count("launch "), count)
                self.assertIn("launch nvim .", session)
            dashboard.open_terminal("quick", folder)
            self.assertIn("quick-access-terminal", launches[-1][0])
            with self.assertRaises(ValueError):
                dashboard.open_terminal("workspace", folder / "gone")
            self.assertEqual(len(launches), 3)
