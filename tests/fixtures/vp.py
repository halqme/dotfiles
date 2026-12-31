"""Stand in for the Vite+ CLI: keep global packages as name@version lines in a file."""

import json
import os
import sys
from pathlib import Path

records = Path(os.environ["TEST_RECORDS"])
state = records / "vp-installed"
args = sys.argv[1:]
with open(records / "vp-args", "a") as log:
    log.write(" ".join(args) + "\n")

installed = {}
if state.exists():
    for line in state.read_text().splitlines():
        name, _, version = line.rpartition("@")
        installed[name] = version

if args[:1] == ["list"]:
    print(json.dumps([{"name": n, "version": v} for n, v in installed.items()]))
elif args[:2] == ["install", "-g"]:
    name, at, version = args[2].rpartition("@")
    if not name:
        name, version = args[2], "0.0.0"
    installed[name] = version
    state.write_text("".join(f"{n}@{v}\n" for n, v in installed.items()))
