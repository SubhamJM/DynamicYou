"""Mirror a selected PipeWire sink monitor to a second output for this session."""
import json
import os
import subprocess
import sys


def command(source, target, nodes):
    sinks = {str(n["id"]): n["info"]["props"] for n in nodes
             if n.get("type") == "PipeWire:Interface:Node"
             and (n.get("info") or {}).get("props", {}).get("media.class") == "Audio/Sink"}
    if source == target or source not in sinks or target not in sinks:
        raise ValueError("Select two available outputs")
    # Bind to serials rather than reusable node IDs, and stop on disconnect.
    return ["pw-loopback", "-n", "DynamicYouShare",
            "-C", str(sinks[source]["object.serial"]),
            "-i", "stream.capture.sink=true node.dont-reconnect=true",
            "-P", str(sinks[target]["object.serial"]),
            "-o", "node.dont-reconnect=true"]


if __name__ == "__main__":
    args = command(*sys.argv[1:], json.loads(subprocess.check_output(["pw-dump"])))
    os.execvp(args[0], args)
