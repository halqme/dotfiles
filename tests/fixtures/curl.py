"""Stand in for curl: record the destination and write a fake Vite+ installer to it."""

import os
import sys
from pathlib import Path

INSTALLER = """set -eu
printf '%s\\n' "$VP_HOME" "$VP_NODE_MANAGER" > "$TEST_RECORDS/installer-env"
test -z "${TEST_INSTALL_FAIL-}" || exit 31
mkdir -p "$VP_HOME/bin"
cat "$TEST_VP" > "$VP_HOME/bin/vp"
chmod +x "$VP_HOME/bin/vp"
"""

args = sys.argv[1:]
if "https://vite.plus" not in args:
    sys.exit("Unexpected download: " + " ".join(args))
destination = Path(args[args.index("-o") + 1])
if destination.is_symlink() or not destination.is_file() or destination.stat().st_size:
    sys.exit("Installer destination must be a new temporary file")
with open(Path(os.environ["TEST_RECORDS"]) / "downloads", "a") as log:
    log.write(f"{destination}\n")
if os.environ.get("TEST_DOWNLOAD_FAIL"):
    destination.write_text("partial download\n")
    sys.exit(22)
destination.write_text(INSTALLER)
