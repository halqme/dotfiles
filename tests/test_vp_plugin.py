"""The vp package manager plugin for mise."""

import unittest

from support import MiseCase


class VpPluginTests(MiseCase):
    def declare(self, **packages):
        """Replace the declared packages; underscores in names become hyphens."""
        self.config.joinpath("config.toml").write_text(
            "[bootstrap.packages]\n"
            + "".join(
                f'"vp:{name.replace("_", "-")}" = "{version}"\n'
                for name, version in packages.items()
            )
        )

    def setUp(self):
        super().setUp()
        self.mise("plugins", "link", "-f", "vp", str(self.config / "plugins/vp"))
        self.vp.parent.mkdir(parents=True)
        self.install_fixture("vp", self.vp)

    def apply(self, *args, **kwargs):
        self.mise("bootstrap", "packages", "apply", "--yes", *args, **kwargs)

    def changes(self):
        return [line for line in self.record("vp-args") if not line.startswith("list")]

    def set_installed(self, *packages):
        self.records.joinpath("vp-installed").write_text(
            "".join(f"{package}\n" for package in packages)
        )

    def test_missing_packages_are_installed_once(self):
        self.declare(demo_tool="latest", pinned_tool="1.2.3")
        self.apply()
        expected = ["install -g demo-tool", "install -g pinned-tool@1.2.3"]
        self.assertEqual(sorted(self.changes()), expected)
        self.apply()
        self.assertEqual(sorted(self.changes()), expected)

    def test_changed_pin_is_installed_and_unlisted_package_is_kept(self):
        self.set_installed("pinned-tool@1.2.3", "kept-tool@9.9.9")
        self.declare(pinned_tool="4.0.0")
        self.apply()
        self.assertEqual(self.changes(), ["install -g pinned-tool@4.0.0"])
        self.assertIn("kept-tool@9.9.9", self.record("vp-installed"))

    def test_upgrade_leaves_pinned_packages_alone(self):
        self.set_installed("demo-tool@1.0.0", "pinned-tool@1.2.3")
        self.declare(demo_tool="latest", pinned_tool="1.2.3")
        self.mise("bootstrap", "packages", "upgrade", "--yes")
        self.assertEqual(self.changes(), ["update -g demo-tool"])

    def test_dry_run_changes_nothing(self):
        self.declare(demo_tool="latest")
        self.apply("--dry-run")
        self.assertEqual(self.changes(), [])

    def test_missing_vp_is_an_error(self):
        self.declare(demo_tool="latest")
        self.vp.unlink()
        self.apply(success=False)

    def test_unreadable_package_list_installs_nothing(self):
        self.declare(demo_tool="latest")
        self.write_executable(
            self.vp,
            '#!/bin/sh\necho "$*" >> "$TEST_RECORDS/vp-args"\necho nope\n',
        )
        self.apply(success=False)
        self.assertEqual(self.changes(), [])


if __name__ == "__main__":
    unittest.main()
