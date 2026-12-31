"""The install:vite-plus task."""

import os
import unittest

from support import MiseCase


class VitePlusTaskTests(MiseCase):
    def install(self, **kwargs):
        self.mise("run", "--skip-tools", "install:vite-plus", **kwargs)

    def assert_installed(self):
        self.assertTrue(os.access(self.vp, os.X_OK), "vp is not installed")

    def assert_installers_removed(self):
        self.assertTrue(self.installers(), "Nothing was downloaded")
        for path in self.installers():
            self.assertFalse(path.exists(), f"Installer was left behind: {path}")

    def test_installs_once_without_taking_over_node(self):
        self.install()
        self.assert_installed()
        self.assertEqual(
            self.record("installer-env"), [str(self.home / ".vite-plus"), "no"]
        )
        self.assert_installers_removed()

        downloads = self.installers()
        self.install()
        self.assertEqual(self.installers(), downloads, "vp was downloaded again")

    def test_vp_on_path_is_not_downloaded(self):
        self.install_fixture("vp", self.bin / "vp")
        self.install()
        self.assertEqual(self.installers(), [])
        self.assertFalse(self.vp.exists())

    def test_failures_leave_nothing_behind_and_allow_a_retry(self):
        for failure in ("TEST_DOWNLOAD_FAIL", "TEST_INSTALL_FAIL"):
            with self.subTest(failure):
                self.install(overrides={failure: "1"}, success=False)
                self.assertFalse(self.vp.exists())
                self.assert_installers_removed()
                self.install()
                self.assert_installed()
                self.assert_installers_removed()
                self.vp.unlink()


if __name__ == "__main__":
    unittest.main()
