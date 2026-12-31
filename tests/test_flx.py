"""bin/flx, with a fake jdix that numbers the environments it prepares."""

import unittest

from support import ROOT, SandboxCase

FLX = str(ROOT / "bin" / "flx")


class FlxTests(SandboxCase):
    commands = SandboxCase.commands + (
        "cut",
        "env",
        "find",
        "grep",
        "head",
        "mv",
        "sed",
        "shasum",
        "sort",
    )

    def setUp(self):
        super().setUp()
        self.install_fixture("jdix", self.bin / "jdix")
        self.env["TEST_BASH"] = self.require("bash")
        self.project = self.home / "project"
        self.project.joinpath("sub").mkdir(parents=True)
        self.flake = self.project / "flake.nix"
        self.flake.write_text("{ }\n")
        self.git("init", "--quiet")
        self.git("add", "flake.nix")

    def git(self, *args):
        self.run_command([self.require("git"), *args], cwd=self.project)

    def flx(self, *args, **kwargs):
        kwargs.setdefault("cwd", self.project)
        return self.run_command([FLX, *args], **kwargs)

    def prepared(self, *options, **kwargs):
        """The number of the environment that a command sees."""
        result = self.flx(*options, "sh", "-c", "echo $PREPARED", **kwargs)
        return result.stdout.strip()

    def test_environment_is_reused_until_the_flake_changes(self):
        self.assertEqual(self.prepared(), "1")
        self.assertEqual(self.prepared(), "1")
        self.assertEqual(self.prepared(cwd=self.project / "sub"), "1")
        self.flake.write_text("{ outputs = _: { }; }\n")
        self.assertEqual(self.prepared(), "2")
        self.project.joinpath("flake.lock").write_text("{}\n")
        self.git("add", "flake.lock")
        self.assertEqual(self.prepared(), "3")

    def test_files_the_flake_cannot_see_do_not_prepare_it_again(self):
        self.assertEqual(self.prepared(), "1")
        self.project.joinpath("untracked.nix").write_text("{ }\n")
        self.project.joinpath("README.md").write_text("changed\n")
        self.assertEqual(self.prepared(), "1")

    def test_refresh_prepares_an_unchanged_flake_again(self):
        self.assertEqual(self.prepared(), "1")
        self.assertEqual(self.prepared("--refresh"), "2")
        self.assertEqual(self.prepared(), "2")

    def test_failed_preparation_is_an_error_and_keeps_the_old_environment(self):
        original = self.flake.read_text()
        self.assertEqual(self.prepared(), "1")
        self.flake.write_text("broken\n")
        for _ in range(2):
            result = self.flx(
                "echo", "ran", overrides={"TEST_JDIX_FAIL": "1"}, success=False
            )
            self.assertEqual(result.stdout, "", "The command ran anyway")
        self.flake.write_text(original)
        self.assertEqual(self.prepared(), "1")

    def test_command_runs_as_if_called_directly(self):
        result = self.flx(
            "sh",
            "-c",
            'echo "$1|$PWD|$TMPDIR"; exit 7',
            "sh",
            "a  b",
            cwd=self.project / "sub",
            success=False,
        )
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stdout, f"a  b|{self.project / 'sub'}|{self.tmp}\n")

    def test_print_env_names_the_script_of_the_current_flake(self):
        path = self.flx("--print-env").stdout.strip()
        script = f'source "{path}" && echo "$PREPARED"'
        output = self.run_command([self.require("bash"), "-c", script]).stdout
        self.assertEqual(output.splitlines()[-1], "1")

    def test_outside_a_flake_nothing_is_prepared(self):
        self.flx("true", cwd=self.home, success=False)
        self.assertEqual(self.record("prepared"), [])


if __name__ == "__main__":
    unittest.main()
