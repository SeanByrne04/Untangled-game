"""Run tools/replay_variants.gd on a folder of candidates, several Godot processes at once."""
import os
import subprocess
import sys

GODOT = os.environ.get("GODOT", "C:/Users/seanb/Desktop/godot/Godot_v4.8-stable_win64_console.exe")
PROJECT = os.path.join(os.path.dirname(__file__), "..", "..")


def verify(folder, workers=8, timeout=3000):
    """Returns {file name: variant index that won, or None}."""
    folder = os.path.abspath(folder).replace("\\", "/")
    procs = []
    for i in range(workers):
        procs.append(subprocess.Popen([GODOT, "--headless", "--path", PROJECT, "-s", "res://tools/replay_variants.gd", "--",
                                       "--dir=" + folder, "--shard=%d/%d" % (i, workers)],
                                      stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True))
    result = {}
    for p in procs:
        out, _ = p.communicate(timeout=timeout)
        for line in out.splitlines():
            if line.startswith("RV "):
                parts = line.split()
                result[parts[1]] = int(parts[3]) if parts[2] == "PASS" else None
    return result
