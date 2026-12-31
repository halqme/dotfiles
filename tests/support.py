"""Temporary homes for tests, isolated from the caller's environment."""

import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "tests" / "fixtures"
MISE_MINIMUM = (2026, 10, 14)


class SandboxCase(unittest.TestCase):
    """A home with spaces in its path, and a PATH holding only the listed commands."""

    commands = ("bash", "sh", "cat", "chmod", "git", "mkdir", "mktemp", "rm", "uname")

    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="dotfiles-test-")
        self.addCleanup(temporary.cleanup)
        self.work = Path(temporary.name).resolve()
        self.home = self.work / "home with spaces"
        self.bin = self.work / "bin"
        self.records = self.work / "records"
        self.tmp = self.work / "tmp"
        for path in (self.home, self.bin, self.records, self.tmp):
            path.mkdir()
        for name in self.commands:
            self.bin.joinpath(name).symlink_to(self.require(name))
        # Do not inherit credentials, activation hooks, or package managers from the caller.
        self.env = {
            "HOME": str(self.home),
            "PATH": str(self.bin),
            "TERM": "dumb",
            "LANG": "C.UTF-8",
            "TMPDIR": str(self.tmp),
            "XDG_CONFIG_HOME": str(self.home / ".config"),
            "XDG_CACHE_HOME": str(self.home / ".cache"),
            "XDG_DATA_HOME": str(self.home / ".local/share"),
            "XDG_STATE_HOME": str(self.home / ".local/state"),
            "GIT_CONFIG_NOSYSTEM": "1",
            "TEST_RECORDS": str(self.records),
        }

    def require(self, name):
        executable = shutil.which(name)
        if not executable:
            self.fail("Missing test prerequisite: " + name)
        return str(Path(executable).resolve())

    def write_executable(self, path, content):
        path.write_text(content)
        path.chmod(0o755)

    def install_fixture(self, name, path):
        """Put an executable at path that runs tests/fixtures/<name>.py."""
        self.write_executable(
            path,
            f'#!/bin/sh\nexec "{sys.executable}" "{FIXTURES / name}.py" "$@"\n',
        )

    def run_command(self, command, *, cwd=None, overrides=None, success=True):
        result = subprocess.run(
            command,
            check=False,
            cwd=cwd or self.home,
            env={**self.env, **(overrides or {})},
            text=True,
            capture_output=True,
            timeout=30,
        )
        diagnostic = " ".join(command) + "\n" + result.stdout + result.stderr
        if success:
            self.assertEqual(result.returncode, 0, diagnostic)
        else:
            self.assertNotEqual(result.returncode, 0, diagnostic)
        return result

    def record(self, name):
        path = self.records / name
        return path.read_text().splitlines() if path.exists() else []


class MiseCase(SandboxCase):
    """A home whose ~/.dotfiles holds this repository's config, driven by the real mise."""

    def setUp(self):
        super().setUp()
        self.mise_path = self.require("mise")
        version = subprocess.check_output([self.mise_path, "--version"], text=True)
        match = re.match(r"(\d+)\.(\d+)\.(\d+)", version)
        if not match or tuple(map(int, match.groups())) < MISE_MINIMUM:
            minimum = ".".join(map(str, MISE_MINIMUM))
            self.fail(f"These tests require mise >= {minimum}; found {version.strip()}")
        self.bin.joinpath("mise").symlink_to(self.mise_path)

        repo = self.home / ".dotfiles"
        self.config = repo / "mise"
        shutil.copytree(ROOT / "mise", self.config)
        repo.joinpath("config").symlink_to(ROOT / "config", target_is_directory=True)
        self.env.update(
            {
                "MISE_CONFIG_DIR": str(self.config),
                "MISE_DATA_DIR": str(self.home / ".local/share/mise"),
                "MISE_STATE_DIR": str(self.home / ".local/state/mise"),
                "MISE_CACHE_DIR": str(self.home / ".cache/mise"),
                "MISE_TRUSTED_CONFIG_PATHS": str(repo),
                "MISE_TASK_RUN_AUTO_INSTALL": "false",
                "MISE_AUTO_ENV": "false",
                "MISE_ENV": "linux",
                "MISE_YES": "1",
                "MISE_COLOR": "0",
            }
        )

        self.vp = self.home / ".vite-plus/bin/vp"
        self.install_fixture("curl", self.bin / "curl")
        self.install_fixture("vp", self.work / "vp")
        self.env["TEST_VP"] = str(self.work / "vp")
        # BSD mktemp can ignore TMPDIR; failed assertions must not leak installers.
        self.addCleanup(self.remove_installers)

    def mise(self, *args, **kwargs):
        return self.run_command([self.mise_path, *args], **kwargs)

    def installers(self):
        """Paths that installers were downloaded to."""
        return [Path(line) for line in self.record("downloads")]

    def remove_installers(self):
        for path in self.installers():
            path.unlink(missing_ok=True)
