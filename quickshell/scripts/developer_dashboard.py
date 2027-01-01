"""On-demand local project and TCP listener snapshot for the island."""
from concurrent.futures import ThreadPoolExecutor
import json
import sys
from pathlib import Path
import re
import subprocess
import tempfile
import shutil


def projects(home):
    roots = [home / "git", home / "Projects"]
    found = {}
    for root in roots + [home / "Projects/git"]:
        if not root.is_dir():
            continue
        try:
            for p in root.iterdir():
                if p.name.startswith(".") or p.is_symlink() or not (p / ".git").exists():
                    continue
                head = p / ".git/logs/HEAD"
                found[p] = (head if head.exists() else p).stat().st_mtime
        except OSError:
            continue
    return sorted(found, key=found.get, reverse=True)


def status(path):
    row = dict(name=path.name, path=str(path), branch="Unavailable", changes=-1,
               ahead=0, behind=0, staged=0, unstaged=0, untracked=0, files=[])
    try:
        raw = subprocess.check_output(
            ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", str(path),
             "status", "--porcelain=v2", "--branch", "-z", "--untracked-files=normal",
             "--ignore-submodules=dirty"], timeout=1.2, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        return row
    records = iter(raw.decode(errors="replace").split("\0"))
    row["changes"] = 0
    oid = ""
    for line in records:
        if line.startswith("# branch.oid "):
            oid = line.split()[-1][:8]
        elif line.startswith("# branch.head "):
            branch = line.split()[-1]
            row["branch"] = oid if branch == "(detached)" else branch
        elif line.startswith("# branch.ab "):
            a, b = line.split()[-2:]
            row.update(ahead=int(a), behind=-int(b))
        elif line.startswith(("1 ", "2 ", "u ", "? ")):
            row["changes"] += 1
            if len(row["files"]) < 100:
                fields = {"?": 1, "1": 8, "2": 9, "u": 10}[line[0]]
                name = line.split(" ", fields)[-1]
                code = "?" if line[0] == "?" else line[2:4].replace(".", "")
                row["files"].append(dict(name=name, code=code))
            if line.startswith("? "):
                row["untracked"] += 1
            else:
                row["staged"] += line[2] != "."
                row["unstaged"] += line[3] != "."
                if line.startswith("2 "):
                    next(records, None)  # original rename path
    return row


def listeners(text, paths=()):
    result = []
    for line in text.splitlines():
        cols = line.split(None, 5)
        if len(cols) < 5 or cols[0] != "LISTEN":
            continue
        host, _, port = cols[3].rpartition(":")
        if not port.isdecimal():
            continue
        owners = re.findall(r'"([^"]+)",pid=(\d+)', cols[5] if len(cols) > 5 else "")
        for name, pid in dict.fromkeys(owners or [("System", "")]):
            project = ""
            if pid:
                try:
                    cwd = (Path("/proc") / pid / "cwd").readlink()
                    project = next((p.name for p in paths if cwd.is_relative_to(p)), "")
                except OSError:
                    pass
            dev = bool(project or re.match(
                r"^(node|deno|bun|python[\d.]*|ruby|php|uvicorn|gunicorn|vite|next-server|flask)$",
                name, re.I))
            result.append(dict(name=name, pid=pid, host=host, port=int(port),
                               project=project, dev=dev))
    return sorted(result, key=lambda r: (not r["dev"], r["port"]))


def snapshot():
    paths = projects(Path.home())
    with ThreadPoolExecutor(max_workers=4) as pool:
        repos = list(pool.map(status, paths[:24]))
    repos.sort(key=lambda r: r["changes"] <= 0)
    try:
        ports = listeners(subprocess.check_output(["ss", "-H", "-ltnp"], timeout=2,
                                                  text=True, errors="replace"), paths)
    except (OSError, subprocess.SubprocessError):
        ports = None
    return dict(repos=repos, ports=ports, omitted=max(0, len(paths)-len(repos)))


def git(path, *args):
    return subprocess.check_output(
        ["git", "--no-optional-locks", "--literal-pathspecs", "-c", "core.fsmonitor=false",
         "-c", "color.ui=false", "-C", str(path), *args], timeout=4,
        stderr=subprocess.DEVNULL).decode(errors="replace")


def history(path):
    raw = git(path, "log", "--all", "--topo-order", "-80", "--format=%H%x00%P%x00%as%x00%s")
    lanes, rows = [], []
    for line in raw.split("\n"):
        if not line:
            continue
        oid, parents, date, subject = line.split("\0", 3)
        if oid not in lanes:
            lanes.append(oid)
        lane = lanes.index(oid)
        after = lanes.copy()
        after.pop(lane)
        for parent in reversed(parents.split()):
            if parent not in after:
                after.insert(lane, parent)
        edges = [[i, after.index(h)] for i, h in enumerate(lanes) if h != oid]
        edges.extend([lane, after.index(h)] for h in parents.split())
        rows.append(dict(oid=oid, date=date, subject=subject, lane=lane, edges=edges))
        lanes = after
    return {"rows": rows}


def commit(path, oid):
    author, date, message = git(path, "show", "-s", "--format=%an%x00%ai%x00%B", oid).split("\0", 2)
    stats = git(path, "diff-tree", "--root", "-r", "--no-commit-id", "--no-renames",
                "--no-ext-diff", "--no-textconv", "--numstat", "-z", "--diff-merges=first-parent", oid)
    files = []
    for record in stats.split("\0"):
        if record:
            plus, minus, name = record.split("\t", 2)
            files.append(dict(name=name, count="Binary" if plus == "-" else f"+{plus}  −{minus}"))
    return dict(author=author, date=date[:16], message=message.strip(), files=files[:200], total=len(files))


def preview(path, oid, name):
    flags = ["--no-ext-diff", "--no-textconv", "--no-renames", "-U3"]
    if oid:
        parts = [git(path, "show", "--format=", "--diff-merges=first-parent", *flags, oid, "--", name)]
    else:
        staged = git(path, "diff", "--cached", *flags, "--", name)
        current = git(path, "diff", *flags, "--", name)
        parts = [label + "\n" + diff for label, diff in (("Staged", staged), ("Unstaged", current)) if diff]
        if not parts:
            tracked = git(path, "ls-files", "--others", "--exclude-standard", "--", name)
            return {"lines": ["Untracked files"] + tracked.splitlines()[:300] if tracked else ["No changes to preview"]}
    lines = "\n".join(parts).splitlines()
    return {"lines": [line[:500] for line in lines[:600]], "truncated": len(lines) > 600 or any(len(line) > 500 for line in lines[:600])}


def inspect(request):
    path = Path(request["path"])
    oid = request.get("oid", "")
    if oid and not re.fullmatch("[a-f0-9]{40}|[a-f0-9]{64}", oid):
        raise ValueError("Invalid revision")
    if request.get("file"):
        return preview(path, oid, request["file"])
    return commit(path, oid) if oid else history(path)


def open_terminal(mode, directory):
    path = Path(directory)
    if not path.is_absolute() or not path.is_dir():
        raise ValueError("Project moved. Refresh the list.")
    if mode == "quick":
        args = ["kitten", "quick-access-terminal", "--instance-group", "dynamic-you",
                "-o", "lines=16", "-o", "hide_on_focus_loss=yes"]
    elif mode in ("terminal", "workspace", "extra"):
        args = ["kitty", "--directory", str(path)]
    else:
        raise ValueError("Unknown terminal action")
    # Paths are passed as arguments, never interpolated into session directives.
    with tempfile.TemporaryFile() as stream:
        if mode in ("workspace", "extra"):
            if not shutil.which("nvim"):
                raise ValueError("Neovim is unavailable")
            args += ["--session", "-"]
            stream.write(b"layout splits\nlaunch nvim .\nlaunch --location=hsplit --bias=32\n")
            if mode == "extra":
                stream.write(b"launch --location=vsplit\n")
            stream.seek(0)
        subprocess.Popen(args, cwd=path, stdin=stream, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)


if __name__ == "__main__" and sys.argv[1:2] == ["open"]:
    try:
        open_terminal(*sys.argv[2:])
    except (ValueError, OSError, TypeError) as exc:
        print(str(exc) if isinstance(exc, ValueError) else "Terminal unavailable")
        sys.exit(1)
    sys.exit(0)


if __name__ == "__main__":
    try:
        print(json.dumps(inspect(json.loads(input())) if "inspect" in sys.argv else snapshot()))
    except (ValueError, OSError, subprocess.SubprocessError):
        print(json.dumps({"error": "Couldn’t read Git data. Refresh and try again."}))
