"""Side-effect free checks shared by staging, previews and the installed desktop report."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from feature_catalog import read_catalog


def qt_tool(name):
    # The unversioned command can point to Qt 5 on a mixed Qt installation.
    for path in (Path("/usr/lib/qt6") / name, Path("/usr/lib/qt6/bin") / name):
        if path.is_file():
            return str(path)
    return shutil.which(name + "6")


def validate_qml(shell):
    entries = read_catalog(shell)
    required = {"shell.qml", "core/FeatureRegistry.qml", "core/Shortcuts.qml",
                "services/ShellIpc.qml", "surfaces/NotchPanel.qml", "qmldir"}
    for entry in entries:
        for key in ("page", "source"):
            if key in entry:
                required.add(entry[key])
    for name in sorted(required):
        if not (shell / name).is_file():
            raise ValueError(f"Missing shell component {name}")
    files = list(shell.glob("*.qml"))
    for folder in ("core", "surfaces", "components", "features", "modules", "services"):
        files.extend((shell / folder).rglob("*.qml"))
    imports = (Path(__file__).resolve().parents[1] / "session/runtime-check.qml").read_text()
    checked = set(re.findall(r"^import ([A-Z][.\w]*)", imports, re.M))
    for file in files:
        code = file.read_text()
        rel = file.relative_to(shell)
        for local in re.findall(r'^import\s+"([^"]+)"', code, re.M):
            # MainDash at the old config root belongs to the retired shell.
            if rel == Path("MainDash.qml"):
                continue
            target = (file.parent / local).resolve()
            if not target.is_relative_to(shell.resolve()) or not target.exists():
                raise ValueError(f"Unresolved import {local} in {rel}")
        if rel.parts[0] in ("core", "surfaces", "features", "components") or str(rel) == "shell.qml":
            for module in re.findall(r"^import ([A-Z][.\w]*)", code, re.M):
                if module not in checked:
                    raise ValueError(f"Unverified runtime import {module} in {rel}. Add it to session/runtime-check.qml.")
            for module in re.findall(r"^import (qs\.[.\w]+)", code, re.M):
                if not (shell / module[3:].replace(".", "/")).is_dir():
                    raise ValueError(f"Unresolved import {module} in {rel}")
    scanner = qt_tool("qmlimportscanner")
    formatter = qt_tool("qmlformat")
    if not scanner and not formatter:
        raise ValueError("Install Qt 6 declarative tools to validate QML (pacman -S qt6-declarative).")
    cmd = [scanner, "-qmlFiles"] if scanner else [formatter, "--ignore-settings"]
    result = subprocess.run([*cmd, *(str(f.relative_to(shell)) for f in files)], cwd=shell,
                            text=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=60)
    # qmlimportscanner reports parse errors on stderr even when it exits with 0.
    errors = [line for line in result.stderr.splitlines() if re.search(r"\.qml:\d+:", line)]
    if result.returncode or errors:
        raise ValueError("QML validation failed: " + ("\n".join(errors[:4]) or result.stderr[-500:]))
    return len(files)


def validate_lua(directory, compositor=False):
    entry = directory / "hyprland.lua"
    for module in re.findall(r'require\("modules\.(\w+)"\)', entry.read_text()):
        if not (directory / f"modules/{module}.lua").is_file():
            raise ValueError(f"Missing Hyprland module {module}")
    files = [entry, *sorted((directory / "modules").glob("*.lua"))]
    compiler = shutil.which("luac")
    if compiler:
        for file in files:
            result = subprocess.run([compiler, "-p", str(file)], capture_output=True, text=True, timeout=5)
            if result.returncode:
                raise ValueError("Lua validation failed: " + result.stderr[-500:])
    if compositor and shutil.which("Hyprland"):
        with tempfile.TemporaryDirectory(prefix="dy-verify-") as runtime:
            env = dict(os.environ, XDG_RUNTIME_DIR=runtime, XDG_CACHE_HOME=runtime, XDG_STATE_HOME=runtime)
            result = subprocess.run(["Hyprland", "--verify-config", "-c", str(entry)],
                                    env=env, capture_output=True, text=True, timeout=20)
            if result.returncode:
                raise ValueError("Staged Hyprland configuration failed validation:\n" +
                                 (result.stdout + result.stderr)[-1500:])
    elif not compiler:
        raise ValueError("Install lua (luac) to validate Hyprland configuration.")
    return len(files)


def validate_palette(path):
    palette = json.loads(path.read_text())
    if not isinstance(palette, dict):
        raise ValueError(f"Expected a palette object in {path}")
    for key in ("primary", "surface", "on_surface"):
        if not re.fullmatch("#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?", str(palette.get(key, ""))):
            raise ValueError(f"Missing or invalid {key} in {path}")
