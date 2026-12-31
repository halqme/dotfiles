"""Stand in for jdix: print a dev environment that exposes how often it was prepared."""

import os
import sys
from pathlib import Path

if sys.argv[1:3] != ["nix", "print-dev-env"]:
    sys.exit("Unexpected jdix command: " + " ".join(sys.argv[1:]))
runs = Path(os.environ["TEST_RECORDS"]) / "prepared"
with open(runs, "a") as log:
    log.write(sys.argv[-1] + "\n")
count = len(runs.read_text().splitlines())

print(f"BASH='{os.environ['TEST_BASH']}'")
print(f"export PREPARED={count}")
print("export TMPDIR=/nonexistent/nix-shell NIX_BUILD_TOP=/nonexistent/nix-shell")
print("echo 'hello from shellHook'")
if os.environ.get("TEST_JDIX_FAIL"):
    sys.exit("error: evaluation failed")
