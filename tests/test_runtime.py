from __future__ import annotations

from datetime import datetime
import os
import tempfile
import unittest
import stat
from pathlib import Path
from unittest import mock

import remctl_runtime


class TerminalPathTests(unittest.TestCase):
    """How setup makes Terminal find remctl (2.10.5)."""

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name)
        self.folder = self.home / "bin"
        self.folder.mkdir()
        (self.folder / "remctl").write_text("#!/bin/sh\n")
        (self.folder / "remctl").chmod(0o755)
        environment = mock.patch.dict(os.environ, {"HOME": str(self.home), "PATH": "/usr/bin:/bin"})
        environment.start()
        self.addCleanup(environment.stop)
        os.environ.pop("ZDOTDIR", None)
        os.environ.pop("XDG_CONFIG_HOME", None)
        self.use_shell("/bin/zsh")

    def use_shell(self, shell):
        patcher = mock.patch.object(remctl_runtime.pwd, "getpwuid", return_value=mock.Mock(pw_shell=shell))
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_folders_that_cannot_be_opened_are_skipped(self):
        # Another tool can leave /usr/local/bin open to root only, and it stays on PATH.
        closed, commands = self.home / "closed", self.home / ".local" / "bin"
        closed.mkdir()
        commands.mkdir(parents=True)
        self.addCleanup(lambda: [folder.chmod(0o700) for folder in (closed, self.folder)])
        closed.chmod(0)
        self.folder.chmod(0)
        for path in (f"{closed}:/usr/bin", f"{closed}:{self.folder}:{commands}"):
            with mock.patch.dict(os.environ, {"PATH": path}):
                self.assertEqual(remctl_runtime.terminal_path(commands).on_path, str(commands) in path)

    def test_only_a_line_that_puts_the_folder_on_path_counts(self):
        adds = [
            'export PATH="$PATH:$HOME/bin"',  # what MailCTL and PhotoCTL write
            "export PATH=$HOME/bin:/usr/local/bin:$PATH",
            '[ -d "${HOME}/bin" ] && PATH="${HOME}/bin:$PATH"',
            f"path+=({self.folder})",
            "export PATH=~/bin:$PATH",
        ]
        does_not = [
            "# export PATH=$HOME/bin:$HOME/.local/bin:/usr/local/bin:$PATH",  # Oh My Zsh's template
            "export PATH=$PATH:/opt/tools # not $HOME/bin",
            'export PATH="$PATH:$HOME/bin/tools:$HOME/binary"',
            "export MANPATH=$HOME/bin",
            "alias go-bin=$HOME/bin",
            'export PATH="~/bin:$PATH"',  # zsh doesn't expand ~ inside quotes
        ]
        for line, expected in [(line, True) for line in adds] + [(line, False) for line in does_not]:
            with self.subTest(line=line):
                (self.home / ".zprofile").write_text(line + "\n")
                self.assertEqual(remctl_runtime.terminal_path(self.folder).in_profile, expected)

    def test_the_line_goes_last_in_the_file_the_login_shell_reads(self):
        (self.home / ".profile").write_text("export EDITOR=vi")  # no newline at the end
        (self.home / "zsh").mkdir()
        posix = '# Added by the RemCTL installer\nexport PATH="$PATH:$HOME/bin"\n'
        fish = '# Added by the RemCTL installer\nfish_add_path --path --append "$HOME/bin"\n'
        for shell, environment, name, expected in [
            ("/bin/zsh", {}, ".zprofile", posix),
            ("/bin/zsh", {"ZDOTDIR": str(self.home / "zsh")}, "zsh/.zprofile", posix),
            # A new .bash_profile would stop bash from reading this .profile.
            ("/bin/bash", {}, ".profile", "export EDITOR=vi\n" + posix),
            ("/opt/homebrew/bin/fish", {}, ".config/fish/conf.d/remctl.fish", fish),
            ("/opt/homebrew/bin/fish", {"XDG_CONFIG_HOME": str(self.home / "xdg")}, "xdg/fish/conf.d/remctl.fish", fish),
        ]:
            with self.subTest(shell=shell, name=name):
                self.use_shell(shell)
                with mock.patch.dict(os.environ, environment):
                    remctl_runtime.add_to_terminal_path(remctl_runtime.terminal_path(self.folder))
                    self.assertTrue(remctl_runtime.terminal_path(self.folder).in_profile)
                self.assertEqual((self.home / name).read_text(), expected)
        self.assertFalse((self.home / ".bash_profile").exists())

    def test_the_last_line_of_setup_works_when_typed(self):
        path = remctl_runtime.terminal_path(self.folder)
        self.assertEqual(path.advice(), [
            f"Try it: {self.folder}/remctl today",
            "To type just remctl, add this line to ~/.zprofile, then open a new Terminal window:",
            '  export PATH="$PATH:$HOME/bin"',
        ])
        remctl_runtime.add_to_terminal_path(path)
        self.assertEqual(remctl_runtime.terminal_path(self.folder).advice(),
                         ["Open a new Terminal window, then try: remctl today"])
        with mock.patch.dict(os.environ, {"PATH": f"/usr/bin:{self.folder}"}):
            self.assertEqual(remctl_runtime.terminal_path(self.folder).advice(), ["Try it: remctl today"])
        # A shell or folder we can't write a line for still gets a command that works.
        self.use_shell("/opt/homebrew/bin/nu")
        self.assertEqual(remctl_runtime.terminal_path(self.home / "my tools").advice(),
                         [f"Try it: '{self.home}/my tools/remctl' today"])


class RuntimeTests(unittest.TestCase):
    def test_capability_host_mode_defaults_to_auto(self):
        self.assertEqual(remctl_runtime.capability_host_mode({}), "auto")

    def test_capability_host_mode_accepts_public_modes(self):
        for mode in ("auto", "force", "direct"):
            with self.subTest(mode=mode):
                self.assertEqual(
                    remctl_runtime.capability_host_mode(
                        {"REMCTL_CAPABILITY_HOST": mode}
                    ),
                    mode,
                )

    def test_capability_host_mode_forces_direct_for_host_child(self):
        self.assertEqual(
            remctl_runtime.capability_host_mode(
                {
                    "REMCTL_CAPABILITY_HOST": "force",
                    "REMCTL_CAPABILITY_HOST_ACTIVE": "1",
                    "REMCTL_STORE_DIR": "/sealed/host/store",
                }
            ),
            "direct",
        )

    def test_custom_store_is_direct_in_auto_and_direct_modes(self):
        for mode in ("auto", "direct"):
            with self.subTest(mode=mode):
                self.assertEqual(
                    remctl_runtime.capability_host_mode(
                        {
                            "REMCTL_CAPABILITY_HOST": mode,
                            "REMCTL_STORE_DIR": "/tmp/test-store",
                        }
                    ),
                    "direct",
                )

    def test_force_mode_rejects_custom_store_conflict(self):
        with self.assertRaisesRegex(ValueError, "conflicts with REMCTL_STORE_DIR"):
            remctl_runtime.capability_host_mode(
                {
                    "REMCTL_CAPABILITY_HOST": "force",
                    "REMCTL_STORE_DIR": "/does/not/exist",
                }
            )

    def test_capability_host_mode_rejects_unknown_values(self):
        with self.assertRaisesRegex(ValueError, "REMCTL_CAPABILITY_HOST"):
            remctl_runtime.capability_host_mode(
                {"REMCTL_CAPABILITY_HOST": "sometimes"}
            )

    def test_capability_host_command_scope_is_explicit(self):
        expected_local = {
            "completion",
            "doctor",
            "list-symbols",
            "mcp",
            "onboard",
            "permissions",
            "setup",
        }
        self.assertEqual(remctl_runtime.LOCAL_COMMANDS, expected_local)
        for command in expected_local:
            self.assertEqual(
                remctl_runtime.capability_host_command_scope(command),
                "local",
            )
        self.assertEqual(
            remctl_runtime.capability_host_command_scope("today"),
            "hosted",
        )
        self.assertEqual(
            remctl_runtime.capability_host_command_scope(None),
            "hosted",
        )
        with self.assertRaisesRegex(ValueError, "unclassified"):
            remctl_runtime.capability_host_command_scope("future-command")

    def test_resolve_store_dir_honors_override(self):
        with mock.patch.dict("os.environ", {"REMCTL_STORE_DIR": "/tmp/reminders-store"}, clear=False):
            self.assertEqual(remctl_runtime.resolve_store_dir(), Path("/tmp/reminders-store"))

    def test_resolve_config_dir_prefers_remctl_override(self):
        with mock.patch.dict("os.environ", {"REMCTL_CONFIG_DIR": "/tmp/remctl-config"}, clear=False):
            self.assertEqual(remctl_runtime.resolve_config_dir(), Path("/tmp/remctl-config"))

    def test_resolve_config_dir_uses_xdg(self):
        with mock.patch.dict(
            "os.environ",
            {"XDG_CONFIG_HOME": "/tmp/xdg-home"},
            clear=True,
        ):
            self.assertEqual(
                remctl_runtime.resolve_config_dir(),
                Path("/tmp/xdg-home/remctl"),
            )

    def test_resolve_binary_path_prefers_env_override(self):
        with mock.patch.dict("os.environ", {"REMCTL_BRIDGE_PATH": "/tmp/custom-bridge"}, clear=False):
            resolved = remctl_runtime.resolve_binary_path("/tmp/remctl", "remctl-bridge", "REMCTL_BRIDGE_PATH")
        self.assertEqual(resolved, Path("/tmp/custom-bridge"))

    def test_resolve_binary_path_finds_sibling_binary(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            script_path = Path(tmpdir) / "remctl"
            bridge_path = Path(tmpdir) / "remctl-bridge"
            script_path.write_text("#!/usr/bin/env python3\n")
            bridge_path.write_text("bridge")
            with mock.patch.dict("os.environ", {}, clear=True):
                resolved = remctl_runtime.resolve_binary_path(
                    str(script_path),
                    "remctl-bridge",
                    "REMCTL_BRIDGE_PATH",
                )
        self.assertEqual(resolved, bridge_path.resolve())

    def test_mask_secret_hides_middle(self):
        self.assertEqual(remctl_runtime.mask_secret("abcdefgh12345678"), "abcd...5678")
        self.assertEqual(remctl_runtime.mask_secret("short"), "*****")

    def test_write_private_text_file_uses_private_permissions(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            path = Path(tmpdir) / "config" / "api-token"
            remctl_runtime.write_private_text_file(path, "secret\n")
            self.assertEqual(path.read_text(), "secret\n")
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(path.parent.stat().st_mode), 0o700)

    def test_due_today_window_uses_start_of_day_bounds(self):
        now = datetime(2026, 4, 18, 14, 30, 0)
        sod, eod = remctl_runtime.due_today_window(now)
        self.assertEqual(sod, datetime(2026, 4, 18, 0, 0, 0))
        self.assertEqual(eod, datetime(2026, 4, 19, 0, 0, 0))

    def test_upcoming_window_starts_at_start_of_day(self):
        now = datetime(2026, 4, 18, 14, 30, 0)
        sod, end = remctl_runtime.upcoming_window(7, now)
        self.assertEqual(sod, datetime(2026, 4, 18, 0, 0, 0))
        self.assertEqual(end, datetime(2026, 4, 26, 0, 0, 0))

    def test_is_safe_remote_url_accepts_public_host(self):
        fake_addrinfo = [(None, None, None, None, ("93.184.216.34", 443))]
        with mock.patch("socket.getaddrinfo", return_value=fake_addrinfo):
            self.assertTrue(remctl_runtime.is_safe_remote_url("https://example.com"))

    def test_is_safe_remote_url_rejects_private_or_local_targets(self):
        cases = [
            ("http://localhost", [(None, None, None, None, ("127.0.0.1", 80))]),
            ("https://internal.example", [(None, None, None, None, ("10.0.0.8", 443))]),
            ("file:///tmp/test", []),
        ]
        for url, addrinfo in cases:
            with self.subTest(url=url):
                patcher = mock.patch("socket.getaddrinfo", return_value=addrinfo)
                if url.startswith("file:"):
                    patcher = mock.patch("socket.getaddrinfo")
                with patcher:
                    self.assertFalse(remctl_runtime.is_safe_remote_url(url))


if __name__ == "__main__":
    unittest.main()
