#!/usr/bin/env python3
"""Unit & integration tests for scripts/shelf_convert.py."""

import json
import os
from pathlib import Path
import shutil
import signal
import socket
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest import mock
import zipfile

SCRIPT = Path(__file__).resolve().parents[2] / "scripts" / "shelf_convert.py"
sys.path.insert(0, str(SCRIPT.parent))
import shelf_convert  # noqa: E402


class ShelfConvertTests(unittest.TestCase):
    def test_unique_path_multipart_and_dirs(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("archive.tar.xz", "archive.tar.bz2", "archive.tar.zst", "archive.tar.gz", "bundle.tgz"):
                p = root / name
                p.write_bytes(b"x")
                cand = shelf_convert.unique_path(p)
                base, suf = shelf_convert.split_name(name)
                self.assertEqual(cand.name, f"{base}-1{suf}")

            dotted_dir = root / "project.v2.final"
            dotted_dir.mkdir()
            self.assertEqual(
                shelf_convert.unique_path(dotted_dir, is_dir=True).name,
                "project.v2.final-1",
            )
            self.assertEqual(
                shelf_convert.unique_path(dotted_dir).name,
                "project.v2.final-1",
            )

    def test_is_dir_extension_skip_and_archive_allowed(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            fake_png_dir = root / "shots.png"
            fake_png_dir.mkdir()
            (fake_png_dir / "note.txt").write_text("hi")

            fake_zip_dir = root / "pack.zip"
            fake_zip_dir.mkdir()

            with self.assertRaises(ValueError):
                shelf_convert.run_batch("to-webp", [str(fake_png_dir)])
            with self.assertRaises(ValueError):
                shelf_convert.run_batch("extract", [str(fake_zip_dir)])

            res = shelf_convert.run_batch("archive-zip", [str(fake_png_dir)])
            self.assertEqual(res["status"], "ok")
            out_zip = Path(res["outputs"][0].replace("file://", ""))
            self.assertTrue(out_zip.is_file())
            self.assertEqual(out_zip.name, "shots.png.zip")

    def test_archive_dedupe_dotted_folders_and_extract(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            a = root / "a" / "proj.v2"
            b = root / "b" / "proj.v2"
            a.mkdir(parents=True)
            b.mkdir(parents=True)
            (a / "one.txt").write_text("1")
            (b / "two.txt").write_text("2")

            res = shelf_convert.run_batch("archive-targz", [str(a), str(b)])
            tar_path = Path(res["outputs"][0].replace("file://", ""))
            with tarfile.open(tar_path, "r:gz") as tf:
                names = set(tf.getnames())
            self.assertIn("proj.v2/one.txt", names)
            self.assertIn("proj.v2-1/two.txt", names)

            ex = shelf_convert.run_batch("extract", [str(tar_path)])
            ex_dir = Path(ex["outputs"][0].replace("file://", ""))
            self.assertTrue((ex_dir / "proj.v2" / "one.txt").is_file())
            self.assertTrue((ex_dir / "proj.v2-1" / "two.txt").is_file())

    def test_extract_tar_xz_and_zip(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            src = root / "sample.txt"
            src.write_text("hello")

            txz = root / "bundle.tar.xz"
            with tarfile.open(txz, "w:xz") as tf:
                tf.add(src, arcname="sample.txt")
            res = shelf_convert.run_batch("extract", [str(txz)])
            out_dir = Path(res["outputs"][0].replace("file://", ""))
            self.assertEqual(out_dir.name, "bundle")
            self.assertEqual((out_dir / "sample.txt").read_text(), "hello")

            zp = root / "pack.zip"
            with zipfile.ZipFile(zp, "w") as zf:
                zf.write(src, "sample.txt")
            res2 = shelf_convert.run_batch("extract", [str(zp)])
            out_dir2 = Path(res2["outputs"][0].replace("file://", ""))
            self.assertEqual(out_dir2.name, "pack")
            self.assertEqual((out_dir2 / "sample.txt").read_text(), "hello")

    def test_offline_local_ip_fallback(self):
        fake_ip_json = json.dumps([
            {"operstate": "DOWN", "addr_info": [{"family": "inet", "local": "10.0.0.9"}]},
            {"operstate": "UP", "addr_info": [
                {"family": "inet", "local": "169.254.1.2"},
                {"family": "inet", "local": "192.168.55.42"},
            ]},
        ])
        fake_proc = subprocess.CompletedProcess(["ip"], 0, fake_ip_json, "")
        with mock.patch.object(socket, "socket", side_effect=OSError("no internet")), \
             mock.patch.object(shutil, "which", return_value="/usr/bin/ip"), \
             mock.patch.object(shelf_convert, "run_managed", return_value=fake_proc):
            self.assertEqual(shelf_convert.local_ip(), "192.168.55.42")

        # When everything fails, gracefully return loopback
        with mock.patch.object(socket, "socket", side_effect=OSError("down")), \
             mock.patch.object(shutil, "which", return_value=None), \
             mock.patch.object(socket, "getaddrinfo", side_effect=OSError("no dns")):
            self.assertEqual(shelf_convert.local_ip(), "127.0.0.1")

    def test_stat_subcommand(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            f = root / "doc.txt"
            f.write_bytes(b"a" * 2048)
            d = root / "folder"
            d.mkdir()
            (d / "x").write_text("1")
            (d / "y").write_text("2")
            empty = root / "empty"
            empty.mkdir()
            missing = root / "nope.bin"

            proc = subprocess.run(
                [sys.executable, str(SCRIPT), "stat"],
                input=json.dumps({"paths": [f.as_uri(), str(d), str(empty), str(missing)]}) + "\n",
                capture_output=True, text=True, check=True,
            )
            data = json.loads(proc.stdout)
            self.assertEqual(data["status"], "ok")
            by_path = {item["path"]: item for item in data["items"]}
            self.assertTrue(by_path[f.as_uri()]["exists"])
            self.assertFalse(by_path[f.as_uri()]["isDir"])
            self.assertEqual(by_path[f.as_uri()]["size"], 2048)
            self.assertEqual(by_path[f.as_uri()]["sizeText"], "2.0 KB")
            self.assertEqual(by_path[f.as_uri()]["children"], -1)
            self.assertTrue(by_path[str(d)]["isDir"])
            self.assertEqual(by_path[str(d)]["children"], 2)
            self.assertEqual(by_path[str(d)]["sizeText"], "2 items")
            self.assertEqual(by_path[str(empty)]["children"], 0)
            self.assertEqual(by_path[str(empty)]["sizeText"], "Empty")
            self.assertFalse(by_path[str(missing)]["exists"])

    @unittest.skipUnless(shutil.which("magick") or shutil.which("convert"), "ImageMagick missing")
    def test_image_convert_and_skip_dir(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            img = root / "dot.png"
            cmd = ["magick"] if shutil.which("magick") else ["convert"]
            subprocess.run(cmd + ["-size", "32x32", "xc:red", str(img)], check=True)
            fake_dir = root / "trap.png"
            fake_dir.mkdir()

            res = shelf_convert.run_batch("to-webp", [str(img), str(fake_dir)])
            self.assertEqual(res["status"], "ok")
            self.assertEqual(len(res["outputs"]), 1)
            self.assertIn("1 skipped", res["message"])
            out = Path(res["outputs"][0].replace("file://", ""))
            self.assertTrue(out.is_file() and out.suffix == ".webp")

    def test_sigterm_cleans_up_child_group(self):
        code = (
            f"import sys; sys.path.insert(0, {str(SCRIPT.parent)!r}); "
            "import shelf_convert; shelf_convert.run_managed(['sleep', '30'])"
        )
        parent = subprocess.Popen([sys.executable, "-c", code])
        time.sleep(0.3)
        children = subprocess.run(
            ["pgrep", "-P", str(parent.pid)], capture_output=True, text=True
        ).stdout.strip().splitlines()
        self.assertEqual(len(children), 1)
        parent.send_signal(signal.SIGTERM)
        parent.wait(timeout=3)
        self.assertEqual(parent.returncode, 128 + signal.SIGTERM)
        alive = []
        for pid in children:
            try:
                os.kill(int(pid), 0)
                alive.append(pid)
            except OSError:
                pass
        self.assertEqual(alive, [])

    @unittest.skipUnless(shutil.which("qrencode"), "qrencode missing")
    def test_qr_serve_smoke(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            f = root / "hello.txt"
            f.write_text("qr-payload")
            proc = subprocess.Popen(
                [sys.executable, str(SCRIPT), "qr-serve", str(f)],
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            )
            try:
                line = proc.stdout.readline()
                payload = json.loads(line)
                if payload.get("status") == "error" and "local network" in payload.get("message", ""):
                    self.skipTest("No LAN IP available in test environment")
                self.assertEqual(payload["status"], "ready")
                self.assertTrue(payload["qr"].startswith("data:image/png;base64,"))
                self.assertEqual(payload["name"], "hello.txt")
                self.assertIn("http://", payload["url"])
                proc.stdin.close()
                proc.wait(timeout=5)
                self.assertEqual(proc.returncode, 0)
            finally:
                if proc.poll() is None:
                    proc.terminate()
                    proc.wait(timeout=3)


if __name__ == "__main__":
    unittest.main()
