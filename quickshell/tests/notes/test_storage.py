"""Exercise the installed helper with temporary XDG directories only."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

HELPER = Path(__file__).resolve().parents[2] / "scripts/notes_store.py"


class StorageTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.env = dict(os.environ, XDG_DATA_HOME=temp.name + "/data", XDG_CACHE_HOME=temp.name + "/cache")

    def run_helper(self, action="load", expected=0, **fields):
        p = subprocess.run([sys.executable, HELPER, action], env=self.env,
                           input=json.dumps(fields) + "\n", text=True, capture_output=True)
        self.assertEqual(p.returncode, expected, p.stderr)
        if action == "load":
            return json.loads(p.stdout)

    def test_cache_migration_and_stale_writers(self):
        old = self.root / "cache/quickshell/notes.json"
        image = old.parent / "notes-media/example.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"example")
        tasks = [dict(id=1, text="example", done=False)]
        old.write_text(json.dumps(dict(todos=tasks, scratchpad=image.as_uri())))
        text = self.run_helper()["scratchpad"]
        image.unlink()
        old.unlink()
        self.assertTrue(text.startswith((self.root / "data").as_uri()))
        self.assertEqual(self.run_helper()["todos"], tasks)
        done = [dict(tasks[0], done=True)]
        self.run_helper("patch-stdin", baseTasks=tasks, todos=done)
        self.run_helper("patch-stdin", baseText=text, scratchpad="different")
        self.run_helper("patch-stdin", expected=4, baseTasks=tasks, todos=[])
        state = self.run_helper()
        self.assertEqual(state["todos"], done)
        self.assertEqual(state["scratchpad"], "different")
        backup, = (self.root / "data/dynamic-you/notepad/backups").glob("tasks-*.json")
        self.assertEqual(json.loads(backup.read_text())["todos"], tasks)

    def test_stale_document(self):
        target = self.root / "README.md"
        target.write_text("newer")
        self.run_helper("export-stdin", expected=3, path=str(target), original="old", text="edit")
        self.assertEqual(target.read_text(), "newer")


if __name__ == "__main__":
    unittest.main()
