"""Validate the same catalog before preview and before publishing a staged shell."""
import json
from pathlib import Path
import re

from desktop_manifest import FEATURES


def read_catalog(shell: Path) -> list[dict]:
    entries = json.loads((shell / "core/features.json").read_text())
    if not isinstance(entries, list) or not entries:
        raise ValueError("Missing feature registrations")
    routes, actions = set(), set()
    for item in entries:
        route = item["route"]
        if not re.fullmatch(r"\w+(?:/\w+)?", route) or route in routes:
            raise ValueError(f"Invalid or duplicate route {route}")
        routes.add(route)
        if not item["title"] or not item["icon"] or not isinstance(item.get("enabled", True), bool):
            raise ValueError(f"Invalid feature metadata for {route}")
        for name in [item["group"], *item.get("requires", [])]:
            if name not in FEATURES:
                raise ValueError(f"Unknown dependency group {name} for {route}")
        for action in item.get("shortcuts", []):
            if action in actions:
                raise ValueError(f"Duplicate shortcut {action}")
            actions.add(action)
        for key in ("source", "page"):
            if key in item:
                path = Path(item[key])
                if path.is_absolute() or ".." in path.parts or path.suffix != ".qml" or not (shell / path).is_file():
                    raise ValueError(f"Invalid {route} source {path}")
    return entries
