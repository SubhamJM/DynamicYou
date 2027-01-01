"""Path-scoped handoff and first-login checks. Also shipped in each release."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time


def ready(release):
    if not release or not (release / "shell.qml").is_file():
        return False
    try:
        check = subprocess.run(["qs", "ipc", "-p", str(release / "shell.qml"),
                                "call", "notch", "getActiveMode"],
                               capture_output=True, timeout=2)
        return check.returncode == 0 and bool(check.stdout.strip())
    except (OSError, subprocess.TimeoutExpired):
        return False


def stop(release):
    subprocess.run(["qs", "kill", "-p", str(release / "shell.qml")],
                   timeout=6, capture_output=True, check=True)


def start(release):
    entry = release / "shell.qml"
    launcher = release / "scripts/launch-quickshell.py"
    for path in (entry, launcher):
        if path.resolve(strict=True) != path:
            raise ValueError(f"Refusing redirected startup file {path}")
    if ready(release):
        return
    subprocess.run([sys.executable, "-B", str(launcher), "-p", str(entry), "-n", "-d"],
                   check=True, timeout=15, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        if ready(release):
            time.sleep(0.25)
            if ready(release):
                return
        time.sleep(0.2)
    raise RuntimeError(f"No response from {entry} after launch")


def identity(path):
    """A deferred restore must never overwrite edits made since activation."""
    if path.is_symlink():
        raise ValueError(f"Linked session path {path}")
    if not path.exists():
        return None
    digest = hashlib.sha256()
    for file in [path, *sorted(path.rglob("*"))] if path.is_dir() else [path]:
        digest.update(os.fsencode(file.relative_to(path)) + b"\0")
        digest.update(str(file.lstat().st_mode).encode() + b"\0")
        if file.is_symlink():
            digest.update(os.fsencode(os.readlink(file)))
        elif file.is_file():
            digest.update(hashlib.sha256(file.read_bytes()).digest())
    return digest.hexdigest()


def trial_record(backup, config, name, previous):
    paths = {}
    for rel in ("dynamic-you/install.json", "dynamic-you/shell-scale", "hypr", "dynamic-you/hypr"):
        target = config / rel
        if str(target) in backup.data["paths"]:
            paths[rel] = identity(target)
    return dict(release=name, previous=previous, install=backup.directory.name, paths=paths)


def restore_profile(owned, backup):
    if previous := backup.data.get("prior_profile"):
        owned["profile"] = previous
    else:
        owned.pop("profile", None)
    owned.pop("trial", None)


def write_atomic(path, text):
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as stream:
        temp = Path(stream.name)
        stream.write(text)
        stream.flush()
        os.fsync(stream.fileno())
    temp.replace(path)


def restore_session(config, backups, trial, owned):
    from matugen.backups import Backup, replace
    previous = trial["previous"]
    if (previous not in owned["releases"] or
            not re.fullmatch(r"dynamic-you(-[0-9]+)?/releases/[a-f0-9]{20}(-[0-9]+)?", previous)):
        raise ValueError("Unknown fallback release")
    release = config / "quickshell" / previous
    entry = release / "shell.qml"
    if entry.resolve(strict=True) != entry:
        raise ValueError("Redirected fallback release")
    directory = backups / trial["install"]
    if directory.parent != backups or directory.resolve(strict=True) != directory:
        raise ValueError("Invalid recovery directory")
    backup = Backup(directory)
    if backup.data["release"] != trial["release"] or backup.data["status"] != "complete":
        raise ValueError("The recovery snapshot no longer matches this release")
    changes = []
    for rel, expected in trial["paths"].items():
        if rel not in ("dynamic-you/install.json", "dynamic-you/shell-scale", "hypr", "dynamic-you/hypr"):
            raise ValueError("Unexpected recovery path")
        target = config / rel
        if target.resolve() != target or identity(target) != expected:
            print(f"Preserving newer edits in {target}", file=sys.stderr)
            continue
        original = backup.data["paths"][str(target)]
        source = directory / original if original else None
        if source and (source.resolve(strict=True) != source or not source.is_relative_to(directory / "original")):
            raise ValueError("Invalid saved session path")
        changes.append((target, source))
    for target, source in changes:
        replace(target, source)
    write_atomic(config / "dynamic-you/current", previous + "\n")
    restore_profile(owned, backup)
    backup.status("failed")
    return release


def first_start():
    config = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config")
    state = Path(os.getenv("XDG_STATE_HOME") or Path.home() / ".local/state") / "dynamic-you"
    backups = state / "install-backups"
    history = state / "install-history/ownership.json"
    release = Path(__file__).resolve().parents[1]
    with (backups / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        owned = json.loads(history.read_text())
        trial = owned.get("trial")
        selected = (config / "dynamic-you/current").read_text().strip()
        if config / "quickshell" / selected != release:
            raise RuntimeError("Selection changed during startup")
        try:
            start(release)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as exc:
            if not trial or trial["release"] != selected or not trial.get("previous"):
                raise RuntimeError("First launch failed. Open Kitty with Super + Return and run ./install.sh --doctor") from exc
            try:
                stop(release)
            except (OSError, subprocess.SubprocessError):
                pass  # A failed process may already be gone.
            fallback = restore_session(config, backups, trial, owned)
            write_atomic(history, json.dumps(owned, indent=2))
            print(f"Launch failed. Restored {fallback}", file=sys.stderr)
            start(fallback)
            return
        if trial and trial["release"] == selected:
            del owned["trial"]
            write_atomic(history, json.dumps(owned, indent=2))


if __name__ == "__main__":
    first_start()
