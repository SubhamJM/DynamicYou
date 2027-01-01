"""Add-only publication of Dynamic You. Only external selectors participate in rollback."""
import ctypes
import errno
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile

from release_layout import adapt_release
from desktop_checks import validate_qml
from session_health import trial_record

RELEASE = re.compile(r"(dynamic-you(?:-[0-9]+)?)/releases/([0-9a-f]{20}(?:-[0-9]+)?)")
EXCLUDE = shutil.ignore_patterns(
    ".*", "__pycache__", "*.pyc", "*.pyo", "*.bak", "*.orig", "*.qslog", "*.log",
    "*.pem", "*.key", "*.env", "*credentials*", "*secret*.json", "*token*.json",
    "default_vpn", "hotspot.json", "utilities.json", "widgets.json", "prefs.json",
    "clock_reminders.json", "chrono.json", "tests", "lucid", "tools",
)


def ignore_private(folder, files):
    ignored = set(EXCLUDE(folder, files))
    # These are the only shipped JSON resources. Local settings, exports and
    # credential stores never enter the release even if present in a checkout.
    allowed = {"theme_schemes.json", "vscode-colors.json", "blur.json", "gravity.json", "gravity-simplified.json"}
    if Path(folder).name == "core":
        allowed.add("features.json")
    for name in files:
        if name.endswith(".json") and name not in allowed:
            if Path(folder).name not in ("i18n", "translations") or not re.fullmatch(r"[a-z]{2}(_[A-Z]{2})?\.json", name):
                ignored.add(name)
    return ignored


def plain(path):
    """Reject linked or noncanonical parents, including dangling symlinks."""
    path = Path(path)
    if not path.is_absolute() or ".." in path.parts or path.resolve() != path:
        raise ValueError(f"Use a real absolute directory without symlinks: {path}")
    return path


def outside(path, qs):
    path = Path(os.path.abspath(path))
    plain(path.parent)
    for dest in (path, path.resolve()):
        if dest.is_relative_to(qs) or qs.is_relative_to(dest):
            raise ValueError(f"Protected Quickshell path or ancestor: {path}")
    return path


def publish_new(source, destination):
    """Linux renameat2(RENAME_NOREPLACE). Never fall back to a clobbering rename."""
    libc = ctypes.CDLL(None, use_errno=True)
    rename = libc.renameat2
    rename.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_int, ctypes.c_char_p, ctypes.c_uint]
    if rename(-100, os.fsencode(source), -100, os.fsencode(destination), 1):
        code = ctypes.get_errno()
        if code == errno.EXDEV:
            raise ValueError("Quickshell and the external staging directory must share a filesystem")
        raise OSError(code, os.strerror(code), str(destination))


def fingerprint(root):
    """Hash layout, modes and contents. Never recurse through the qs -> . import alias."""
    digest = hashlib.sha256()
    for path in sorted(root.rglob("*")):
        rel = path.relative_to(root).as_posix()
        mode = path.lstat().st_mode
        if stat.S_ISLNK(mode):
            if rel != "qs" or os.readlink(path) != ".":
                raise ValueError(f"Unexpected release symlink: {rel}")
            content = "."
        elif stat.S_ISREG(mode):
            content = hashlib.sha256(path.read_bytes()).hexdigest()
        elif stat.S_ISDIR(mode):
            content = ""
        else:
            raise ValueError(f"Unsupported release file: {rel}")
        digest.update(json.dumps([rel, mode, content]).encode() + b"\n")
    return digest.hexdigest()


def atomic_write(path, data, mode=0o600):
    plain(path.parent).mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        tmp = Path(stream.name)
        try:
            stream.write(data)
            stream.flush()
            os.fchmod(stream.fileno(), mode)
            os.fsync(stream.fileno())
            tmp.replace(path)
        finally:
            tmp.unlink(missing_ok=True)


class Releases:
    def __init__(self, config, state, bin_dir):
        self.qs = config / "quickshell"
        self.current = config / "dynamic-you/current"
        self.launcher = bin_dir / "dynamic-you"
        self.history = state / "dynamic-you/install-history"
        self.record = self.history / "ownership.json"

    def validate(self):
        plain(self.qs)
        if self.qs.exists() and not self.qs.is_dir():
            raise ValueError(f"Quickshell root is not a directory: {self.qs}")
        for path in (self.current, self.launcher, self.record):
            outside(path, self.qs)
            plain(path)
            if path.exists() and not path.is_file():
                raise ValueError(f"Occupied destination: {path}")
        owned = self.ownership()
        if self.launcher.exists() and hashlib.sha256(self.launcher.read_bytes()).hexdigest() not in owned.get("launchers", []):
            raise ValueError(f"Preserving unrelated or edited launcher: {self.launcher}. Choose another XDG_BIN_HOME.")
        for name in ("prefs.json", "widgets.json", "chrono.json", "clock_reminders.json",
                     "hotspot.json", "default_vpn", "utilities.json"):
            plain(self.current.parent / name)
        if self.current.exists():
            self.selected()

    def ownership(self):
        if not self.record.exists():
            return {}
        data = json.loads(self.record.read_text())
        if not isinstance(data, dict) or data.get("format") != "dynamic-you-v1" or not re.fullmatch(r"dynamic-you(?:-[0-9]+)?", str(data.get("namespace"))):
            raise ValueError(f"Unrecognized ownership record: {self.record}")
        return data

    def selected(self):
        if not self.current.exists():
            return None
        name = plain(self.current).read_text().strip()
        if not RELEASE.fullmatch(name) or name not in self.ownership().get("releases", {}):
            raise ValueError(f"Preserving unrecognized selector: {self.current}")
        return plain(self.qs / name)

    def namespace(self):
        owned = self.ownership()
        if owned:
            folder = self.qs / owned["namespace"]
            releases = folder / "releases"
            if not folder.is_symlink() and not releases.is_symlink() and releases.is_dir():
                info = releases.stat()
                if owned["identity"] == [info.st_dev, info.st_ino]:
                    return folder
        candidate = self.qs / "dynamic-you"
        index = 1
        while os.path.lexists(candidate):
            index += 1
            candidate = self.qs / f"dynamic-you-{index}"
        return candidate

    @staticmethod
    def stage(payload, repo, executable):
        shutil.copytree(repo / "quickshell", payload, symlinks=True, ignore=ignore_private)
        # Validate links before any adapters or permission changes run.
        fingerprint(payload)
        adapt_release(payload, repo)
        validate_qml(payload)
        for folder in ("scripts", "luciddocks", "inir/sdata/dist-arch"):
            executable(payload / folder)
        return fingerprint(payload)

    def publish(self, repo, executable):
        self.validate()
        self.qs.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=self.qs.parent, prefix=".dy-stage-") as directory:
            temp = Path(directory)
            payload = temp / "payload"
            digest = self.stage(payload, repo, executable)
            owned = self.ownership()
            known = owned.get("releases", {})
            namespace = self.namespace()
            base = namespace / "releases"
            dest = base / digest[:20]
            suffix = 1
            while os.path.lexists(dest):
                name = str(dest.relative_to(self.qs))
                if known.get(name) == digest and not dest.is_symlink() and dest.is_dir():
                    try:
                        if fingerprint(dest) == digest:
                            return dest
                    except (OSError, ValueError):
                        pass  # Retain a locally edited release, including unexpected links.
                suffix += 1
                dest = base / f"{digest[:20]}-{suffix}"
            self.qs.mkdir(exist_ok=True)
            plain(self.qs)
            if namespace.exists():
                if namespace != self.namespace() or not owned:
                    raise ValueError("Release namespace changed during staging")
                plain(base)
                publish_new(payload, dest)
            else:
                fresh = temp / "namespace"
                (fresh / "releases").mkdir(parents=True)
                payload.rename(fresh / "releases" / dest.name)
                publish_new(fresh, namespace)
            info = base.stat()
            known[str(dest.relative_to(self.qs))] = digest
            owned.update(format="dynamic-you-v1", namespace=namespace.name,
                         identity=[info.st_dev, info.st_ino], releases=known)
            atomic_write(self.record, json.dumps(owned, indent=2).encode())
            return dest

    def activate(self, repo, dest, backup, profile):
        self.validate()
        launcher = (repo / "scripts/dynamic-you").read_bytes()
        owned = self.ownership()
        if not self.launcher.exists() or self.launcher.read_bytes() != launcher:
            backup.remember(self.launcher)
            atomic_write(self.launcher, launcher, 0o755)
        owned["launchers"] = sorted(set(owned.get("launchers", [])) | {hashlib.sha256(launcher).hexdigest()})
        backup.remember(self.current)
        name = str(dest.relative_to(self.qs))
        previous = self.current.read_text().strip() if self.current.exists() else None
        backup.data["prior_profile"] = owned.get("profile")
        owned["profile"] = profile
        if previous != name:
            owned["trial"] = trial_record(backup, self.current.parent.parent, name, previous)
        backup.data["release"] = name
        backup.data["profile"] = profile
        backup.save()
        atomic_write(self.record, json.dumps(owned, indent=2).encode())
        atomic_write(self.current, (name + "\n").encode())

    def import_settings(self, repo, backup=None):
        for name in ("prefs.json", "widgets.json"):
            old = self.qs / "lucidprefs" / name
            target = self.current.parent / name
            if os.path.lexists(target) or not old.is_file():
                continue
            if plain(old).is_relative_to(repo.resolve()):
                raise ValueError("Settings import requires a user configuration, not a checkout")
            value = json.loads(old.read_text())
            if not isinstance(value, dict):
                raise ValueError(f"Expected a settings object in {old}")
            if backup:
                backup.remember(target)
            plain(target.parent).mkdir(parents=True, exist_ok=True)
            with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
                file = Path(tmp) / name
                atomic_write(file, json.dumps(value, indent=2).encode())
                publish_new(file, target)
