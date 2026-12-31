"""The Zsh startup scripts."""

import unittest

from support import ROOT, MiseCase


class ZshTests(MiseCase):
    def setUp(self):
        super().setUp()
        self.zsh = self.require("zsh")
        self.env["SHELL"] = self.zsh
        self.env["HOMEBREW_PREFIX"] = str(self.work / "homebrew")

    def run_zsh(self, script, **kwargs):
        return self.run_command([self.zsh, "-f", "-c", script], **kwargs)

    def test_linux_shell_starts_without_optional_tools_or_mac_credentials(self):
        self.mise("bootstrap", "--only", "dotfiles,mise-shell-activate", "--yes")
        self.write_executable(self.bin / "podman", "#!/bin/sh\n")
        self.run_zsh("""
            source "$HOME/.zshenv"
            source "$HOME/.zshrc"
            [[ $aliases[d] == podman ]] || exit 1
            [[ -z ${SSH_AUTH_SOCK-} ]] || exit 2
        """)

    def test_plugin_loader_prefers_homebrew_and_falls_back_to_local(self):
        local = self.home / ".local/share/zsh/demo/plugin.zsh"
        brew = self.work / "homebrew/share/demo/plugin.zsh"
        for path, origin in ((local, "local"), (brew, "homebrew")):
            path.parent.mkdir(parents=True)
            path.write_text(f"origin={origin}\n")
        script = """
            source "$HOME/.dotfiles/config/zsh/lib/loader.zsh"
            zsh_source_plugin demo plugin.zsh || exit 1
            if zsh_source_plugin demo missing.zsh; then exit 2; fi
            print $origin
        """
        self.assertEqual(self.run_zsh(script).stdout, "homebrew\n")
        brew.unlink()
        self.assertEqual(self.run_zsh(script).stdout, "local\n")

    def test_scripts_have_valid_syntax(self):
        for path in sorted((ROOT / "config/zsh").rglob("*.zsh")):
            with self.subTest(path=path.relative_to(ROOT)):
                self.run_command([self.zsh, "-n", str(path)])


if __name__ == "__main__":
    unittest.main()
