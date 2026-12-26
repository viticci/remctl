"""The commands folder: ~/.local/bin since 2.12.0, and upgrades that move them there from ~/bin.

Each test has its own home folder. Set REMCTL_TEST_DISTRIBUTION_APP to a built app
to skip compiling one for every install.
"""

from __future__ import annotations

import json
import os
import plistlib
import shutil
import signal
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from tests import installer_safety


ROOT = Path(__file__).resolve().parents[1]
INSTALL, UNINSTALL = ROOT / "install.sh", ROOT / "uninstall.sh"
LABEL = "net.macstories.remctl.capability-host"
COMMANDS = ("remctl", "rctl", "reminders")


@unittest.skipUnless(sys.platform == "darwin" and shutil.which("swiftc"), "macOS installer test")
class CommandsFolderTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix="rcmd-", dir="/private/tmp")
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name).resolve() / "home"
        self.old, self.new = self.home / "bin", self.home / ".local" / "bin"
        self.support = self.home / "Library" / "Application Support"
        self.client = self.support / "RemCTL" / "Client"
        self.agents = self.home / "Library" / "LaunchAgents"
        self.app = self.home / "Applications" / "RemCTL Capability Host.app"
        self.agents.mkdir(parents=True)
        scratch = self.home.parent / "tmp"
        scratch.mkdir()
        self.environment = installer_safety.isolated(self.home)
        self.environment.update(REMCTL_SKIP_LAUNCHSERVICES="1", REMCTL_CODESIGN_IDENTITY="-",
                                PYTHONDONTWRITEBYTECODE="1", PATH="/usr/bin:/bin:/usr/sbin:/sbin", TMPDIR=str(scratch))

    def run_script(self, script: Path, *arguments: str, fails: bool = False, **environment: str) -> str:
        built = os.environ.get("REMCTL_TEST_DISTRIBUTION_APP")
        if script == INSTALL:
            arguments = ("--shell-completions", "none", *arguments)
            if built:
                arguments = ("--prebuilt", built, "--allow-local-build", *arguments)
        result = subprocess.run([str(script), *arguments], cwd=self.home, env=installer_safety.check({**self.environment, **environment}), text=True,
                                stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=240)
        self.assertEqual(result.returncode != 0, fails, result.stdout)
        return result.stdout

    def install(self, *arguments: str, **options) -> str:
        return self.run_script(INSTALL, *arguments, **options)

    def make_old_default(self, *, from_2_7_2: bool = False) -> None:
        """An install in ~/bin with nothing recorded about who chose it, as 2.7.3 to 2.11.4 left it."""
        self.install(REMCTL_BIN_DIR=str(self.old))
        record = self.client / ".remctl-install-manifest.json"
        value = json.loads(record.read_text())
        del value["binDirChosen"]
        record.write_text(json.dumps(value))
        if from_2_7_2:
            (self.old / "remctl").unlink()
            record.unlink()
            for path in [path for path in self.client.rglob("*") if path.is_file()]:
                target = self.old / path.relative_to(self.client)
                target.parent.mkdir(exist_ok=True)
                path.rename(target)
            shutil.rmtree(self.client)
            self.write_record(self.old)

    def write_record(self, folder: Path) -> None:
        """The install record that versions before 2.7.3 kept beside the command."""
        import hashlib
        entries = {}
        for path in sorted(folder.rglob("*")):
            if path.is_symlink():
                entries[str(path.relative_to(folder))] = {"type": "symlink", "target": os.readlink(path)}
            elif path.is_file():
                entries[str(path.relative_to(folder))] = {"type": "file", "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        record = folder / ".remctl-install-manifest.json"
        record.write_text(json.dumps({"version": 1, "entries": entries}))
        record.chmod(0o600)

    def tree(self) -> dict[str, str]:
        """Every file, link, and folder in the home folder. A file is named by its inode, which a rollback keeps."""
        return {str(path.relative_to(self.home)): "-> " + os.readlink(path) if path.is_symlink()
                else "folder" if path.is_dir() else str(path.stat().st_ino) for path in self.home.rglob("*")}

    def links(self, folder: Path) -> dict[str, str]:
        return {path.name: os.readlink(path) for path in folder.iterdir()} if folder.is_dir() else {}

    def assert_new_layout(self, old: tuple[str, ...] = COMMANDS, short: tuple[str, ...] = COMMANDS[1:]) -> None:
        """~/.local/bin has only the commands, ~/bin only links to the main one, and each of them runs."""
        self.assertEqual(self.links(self.new), {"remctl": str(self.client / "remctl"), **{name: "remctl" for name in short}})
        self.assertEqual(self.links(self.old), {name: str(self.new / "remctl") for name in old})
        for command in [self.new / "remctl", *(self.old / name for name in old)]:
            done = subprocess.run([str(command), "--version"], env=self.environment, capture_output=True, text=True, timeout=60)
            self.assertEqual(done.returncode, 0, done.stderr)
        self.assert_no_leftovers()

    def assert_no_leftovers(self) -> None:
        litter = [path for path in self.home.rglob("*") if "remctl" in path.name and ("stage" in path.name or "backup" in path.name)]
        self.assertEqual(litter + list((self.home.parent / "tmp").iterdir()), [])

    # New installs

    def test_new_install_leaves_home_bin_alone_and_uninstall_keeps_the_folder(self) -> None:
        self.install("--dry-run")
        self.assertFalse((self.home / ".local").exists())
        self.install()
        self.assert_new_layout(old=())
        self.assertFalse(self.old.exists())
        # Installed again, and it stays there.
        self.assertNotIn("moved", self.install())
        self.assert_new_layout(old=())
        self.run_script(UNINSTALL)
        self.assertEqual((os.listdir(self.new), self.client.exists(), self.app.exists()), ([], False, False))

    def test_new_install_with_raycast_also_links_the_path_the_store_version_needs(self) -> None:
        (self.support / "com.raycast.macos").mkdir(parents=True)
        before = self.tree()
        self.install(fails=True, REMCTL_TEST_PUBLISH_FAIL_AT="-1")
        self.assertNotIn("bin", self.tree())
        self.assertFalse(self.new.exists())
        self.assertEqual({name for name in self.tree() if name.endswith("remctl")}, {name for name in before if name.endswith("remctl")})
        self.install()
        self.assert_new_layout(old=("remctl",))
        # Someone removed the link: an upgrade doesn't bring it back.
        (self.old / "remctl").unlink()
        self.install()
        self.assert_new_layout(old=())
        # Raycast is installed but hasn't been opened yet.
        self.run_script(UNINSTALL)
        shutil.rmtree(self.support / "com.raycast.macos")
        (self.home / "Applications" / "Raycast.app").mkdir(parents=True)
        self.install()
        self.assert_new_layout(old=("remctl",))

    def test_folders_on_path_that_cannot_be_opened_do_not_stop_the_installer(self) -> None:
        # A root-only /usr/local/bin, as on one of the Macs that runs RemCTL.
        closed = self.home / "closed"
        closed.mkdir()
        self.addCleanup(closed.chmod, 0o700)
        self.environment["PATH"] = f"{closed}:{self.environment['PATH']}"
        self.make_old_default()
        closed.chmod(0)
        self.install()
        self.assert_new_layout()
        # Without a readable record, the installer looks for the commands on PATH.
        (self.client / ".remctl-install-manifest.json").unlink()
        self.assertIn("changed since RemCTL installed them", self.install("--dry-run"))
        self.assertNotIn("Permission denied", self.install("--dry-run"))

    # Upgrades from the old default

    def test_upgrade_moves_the_old_default_and_old_paths_keep_working(self) -> None:
        self.make_old_default()
        service = self.agents / "net.macstories.remctl.mcp-http.plist"
        value = {"Label": "net.macstories.remctl.mcp-http", "ProcessType": "Interactive", "RunAtLoad": True,
                 "ProgramArguments": ["/custom/python3", str(self.old / "remctl"), "mcp", "serve", "--http"],
                 "EnvironmentVariables": {"ADDED_BY_HAND": "yes"}}
        service.write_bytes(plistlib.dumps(value))
        (self.old / "mailctl").symlink_to("/usr/bin/true")
        before = self.tree()
        output = self.install(fails=True, REMCTL_TEST_PUBLISH_FAIL_AT="-1")
        self.assertIn("injected publish failure", output)
        self.assertEqual(self.tree(), before)

        output = self.install()
        self.assertIn(f"commands moved from {self.old} to {self.new}", output)
        self.assertEqual(os.readlink(self.old / "mailctl"), "/usr/bin/true")
        (self.old / "mailctl").unlink()
        self.assert_new_layout()
        value["ProgramArguments"][1] = str(self.new / "remctl")
        self.assertEqual(plistlib.loads(service.read_bytes()), value)
        after = self.tree()
        self.assertNotIn("moved", self.install())
        self.assert_new_layout()
        self.assertEqual({name for name in self.tree()}, set(after))

        (self.old / "mailctl").symlink_to("/usr/bin/true")
        dry = self.run_script(UNINSTALL, "--dry-run")
        self.assertIn(f"{self.old}/remctl", dry)
        self.run_script(UNINSTALL)
        self.assertEqual((os.listdir(self.old), os.listdir(self.new), self.client.exists()), (["mailctl"], [], False))

    def test_upgrade_from_2_7_2_moves_the_files_and_the_commands_in_one_step(self) -> None:
        self.make_old_default(from_2_7_2=True)
        (self.old / "rctl").unlink()  # Someone removed one short name.
        before = self.tree()
        self.assertIn("bin/remctl_mcp.py", before)
        for fail_at in ("4", "33", "-1"):
            self.install(fails=True, REMCTL_TEST_PUBLISH_FAIL_AT=fail_at)
            self.assertEqual(self.tree(), before, fail_at)
        output = self.install()
        self.assertIn("Quit and reopen Claude Desktop", output)
        self.assert_new_layout(old=("remctl", "reminders"))

    # A folder somebody chose

    def test_a_folder_somebody_chose_stays(self) -> None:
        # ~/bin named explicitly since 2.12.0 is a choice, and an upgrade keeps it.
        self.install(REMCTL_BIN_DIR=str(self.old))
        self.assertIn(f"commands in {self.old}", self.install())
        self.assertEqual(self.links(self.old)["remctl"], str(self.client / "remctl"))
        self.assertFalse(self.new.exists())
        # So is PREFIX, even when it names the home folder.
        self.install(PREFIX=str(self.home))
        self.install()
        self.assertFalse(self.new.exists())
        # Any other folder was always a choice.
        tools = self.home / "tools"
        self.install(REMCTL_BIN_DIR=str(tools))
        self.assertEqual(self.links(self.old), {})
        self.install()
        self.assertEqual(sorted(self.links(tools)), sorted(COMMANDS))
        self.assertFalse(self.new.exists())

    def test_a_custom_prefix_and_app_folder_are_found_without_naming_them_again(self) -> None:
        tools = self.home / "My Tools"
        # A test install keeps its LaunchAgent under PREFIX.
        chosen = {"PREFIX": str(tools), "REMCTL_APP_DIR": str(tools / "My Apps"), "REMCTL_LAUNCH_AGENT_DIR": str(tools / "Agents")}
        self.install(**chosen)
        found = {"REMCTL_LAUNCH_AGENT_DIR": chosen["REMCTL_LAUNCH_AGENT_DIR"]}
        before = sorted(name for name in self.tree() if name.endswith("RemCTL Capability Host.app"))
        self.install(**found)
        self.assertEqual(sorted(name for name in self.tree() if name.endswith("RemCTL Capability Host.app")), before)
        self.assertEqual(sorted(self.links(tools / "bin")), sorted(COMMANDS))
        self.assertFalse(self.new.exists() or self.old.exists())
        self.run_script(UNINSTALL, **found)
        self.assertEqual((os.listdir(tools / "bin"), os.listdir(tools / "My Apps")), ([], []))

    def test_choosing_another_folder_later_takes_the_links_in_home_bin_along(self) -> None:
        self.make_old_default()
        self.install()
        tools = self.home / "tools"
        self.install(REMCTL_BIN_DIR=str(tools))
        self.assertEqual(self.links(self.new), {})
        self.assertEqual(self.links(self.old), {name: str(tools / "remctl") for name in COMMANDS})
        # Back to ~/bin, on purpose.
        self.install(REMCTL_BIN_DIR=str(self.old))
        self.assertEqual(self.links(tools), {})
        self.assertEqual(self.links(self.old), {"remctl": str(self.client / "remctl"), "rctl": "remctl", "reminders": "remctl"})
        self.run_script(UNINSTALL)
        self.assertEqual(os.listdir(self.old), [])

    # Files that aren't RemCTL's

    def test_another_remctl_in_the_new_folder_stops_the_upgrade(self) -> None:
        self.make_old_default()
        self.new.mkdir(parents=True)
        for make in (lambda path: path.write_text("#!/bin/sh\necho kerberos\n"), lambda path: path.symlink_to("/usr/bin/true")):
            make(self.new / "remctl")
            before = self.tree()
            self.assertIn(f"{self.new}/remctl isn't part of RemCTL", self.install(fails=True))
            self.assertEqual(self.tree(), before)
            (self.new / "remctl").unlink()
        # The same beside the record of a RemCTL that is long gone, whether or not it lists a remctl.
        (self.new / "remctl").write_text("old copy")
        self.write_record(self.new)
        for note in (None, "{}"):
            (self.new / "remctl").write_text("#!/bin/sh\necho kerberos\n")
            if note:
                (self.new / ".remctl-install-manifest.json").write_text(note)
            before = self.tree()
            output = self.install(fails=True)
            self.assertIn(f"{self.new}/remctl isn't part of RemCTL", output)
            self.assertNotIn("Trash", output)
            self.assertEqual(self.tree(), before)
        (self.new / "remctl").unlink()
        (self.new / ".remctl-install-manifest.json").unlink()
        # The same for a new install, which has nothing in ~/bin.
        self.run_script(UNINSTALL)
        (self.new / "remctl").write_text("#!/bin/sh\necho kerberos\n")
        self.assertIn("isn't part of RemCTL", self.install(fails=True))
        self.assertEqual((self.new / "remctl").read_text(), "#!/bin/sh\necho kerberos\n")

    def test_a_short_name_of_another_tool_stays(self) -> None:
        self.make_old_default()
        self.new.mkdir(parents=True)
        (self.new / "rctl").symlink_to("/usr/bin/true")
        (self.old / "reminders").unlink()
        (self.old / "reminders").write_text("mine")
        output = self.install()
        self.assertIn(f"{self.new}/rctl belongs to something else", output)
        self.install()
        self.assertEqual(self.links(self.new), {"remctl": str(self.client / "remctl"), "rctl": "/usr/bin/true", "reminders": "remctl"})
        self.assertEqual((self.old / "reminders").read_text(), "mine")
        self.assertEqual(os.readlink(self.old / "rctl"), str(self.new / "remctl"))
        self.run_script(UNINSTALL)
        self.assertEqual((os.listdir(self.new), os.listdir(self.old)), (["rctl"], ["reminders"]))

    def test_another_remctl_in_home_bin_is_no_reason_to_stop_a_new_install(self) -> None:
        self.old.mkdir()
        (self.old / "remctl").write_text("#!/bin/sh\necho checkout\n")
        self.install()
        self.assertEqual((self.old / "remctl").read_text(), "#!/bin/sh\necho checkout\n")
        self.assertEqual(sorted(self.links(self.new)), sorted(COMMANDS))

    # Links and folders that already exist

    def test_personal_links_between_the_two_folders_never_make_a_loop(self) -> None:
        for old_layout, target in ((False, str(self.old / "remctl")), (True, "../../bin/remctl")):
            with self.subTest(old_layout=old_layout, target=target):
                self.make_old_default(from_2_7_2=old_layout)
                self.new.mkdir(parents=True, exist_ok=True)
                (self.new / "remctl").symlink_to(target)
                (self.new / "rctl").symlink_to(self.old / "rctl")
                self.install()
                self.assert_new_layout()
                self.run_script(UNINSTALL)
        # The personal link outlived RemCTL.
        (self.new / "remctl").symlink_to(self.old / "remctl")
        self.install()
        self.assert_new_layout(old=())

    def test_one_folder_that_is_a_link_to_the_other(self) -> None:
        for real, link in ((self.new, self.old), (self.old, self.new)):
            with self.subTest(link=link.name):
                real.mkdir(parents=True)
                link.parent.mkdir(exist_ok=True)
                link.symlink_to(real)
                self.make_old_default()
                self.install()
                self.install()
                expected = {"remctl": str(self.client / "remctl"), "rctl": "remctl", "reminders": "remctl"}
                self.assertEqual((self.links(self.old), self.links(self.new)), (expected, expected))
                self.assert_no_leftovers()
                self.run_script(UNINSTALL)
                self.assertEqual(os.listdir(real), [])
                link.unlink()
                real.rmdir()

    def test_missing_and_read_only_folders(self) -> None:
        # ~/.local/bin can't be written: an upgrade stays where it is, and moves later.
        self.make_old_default()
        self.new.mkdir(parents=True)
        self.addCleanup(lambda: [folder.chmod(0o700) for folder in (self.old, self.new) if folder.exists()])
        self.new.chmod(0o500)
        self.assertIn(f"commands stay in {self.old}", self.install())
        self.assertEqual(self.links(self.old)["remctl"], str(self.client / "remctl"))
        self.new.chmod(0o700)
        # ~/bin can't be written: its links into the client folder still work.
        self.old.chmod(0o500)
        self.assertIn("They still work", self.install())
        self.assertEqual(self.links(self.old)["remctl"], str(self.client / "remctl"))
        self.assertEqual(sorted(self.links(self.new)), sorted(COMMANDS))
        # Uninstall takes those links too, so it needs to write to both folders. Until then it removes nothing.
        before = self.tree()
        for closed in (self.old, self.new):
            self.old.chmod(0o700)
            closed.chmod(0o500)
            self.assertIn(f"Nothing was removed: RemCTL has files in {closed}", self.run_script(UNINSTALL, fails=True))
            self.assertEqual(self.tree(), before)
            closed.chmod(0o700)
        self.run_script(UNINSTALL)
        self.assertEqual((self.links(self.old), self.links(self.new)), ({}, {}))
        # A new install has nowhere else to go, so it says so and changes nothing.
        shutil.rmtree(self.old)
        self.new.chmod(0o500)
        before = self.tree()
        self.assertIn(f"commands go in {self.new}", self.install(fails=True))
        self.assertEqual(self.tree(), before)
        self.new.chmod(0o700)
        # ~/bin is gone: nothing to link.
        self.make_old_default()
        shutil.rmtree(self.old)
        self.install()
        self.assert_new_layout(old=())
        self.assertFalse(self.old.exists())

    def test_uninstall_removes_nothing_until_it_can_write_to_every_folder(self) -> None:
        self.install()
        settings = self.home / ".config" / "remctl"
        (settings / "saved").mkdir(parents=True)
        (settings / "saved" / "settings.json").write_text("{}")
        folders = (self.client / "completions", settings.parent, settings / "saved")
        self.addCleanup(lambda: [folder.chmod(0o700) for folder in folders if folder.exists()])
        before = self.tree()
        for folder in folders:
            with self.subTest(folder=folder.name):
                folder.chmod(0o500)
                self.assertIn(f"Nothing was removed: RemCTL has files in {folder},", self.run_script(UNINSTALL, fails=True))
                self.assertEqual(self.tree(), before)
                folder.chmod(0o700)
        # Reset to a file's permissions, a folder can be listed but nothing in it removed.
        (settings / "saved").chmod(0o600)
        self.assertIn(f"Nothing was removed: RemCTL has files in {settings / 'saved'},", self.run_script(UNINSTALL, fails=True))
        (settings / "saved").chmod(0o700)
        self.assertEqual(self.tree(), before)
        # Settings that stay don't matter.
        settings.parent.chmod(0o500)
        self.run_script(UNINSTALL, "--keep-config")
        self.assertEqual((self.client.exists(), self.app.exists(), settings.exists()), (False, False, True))

    def test_uninstall_ignores_a_read_only_folder_whose_remctl_is_another_tool(self) -> None:
        self.install()
        (self.new / "remctl").unlink()
        (self.new / "remctl").symlink_to("/usr/bin/true")
        self.addCleanup(self.new.chmod, 0o700)
        self.new.chmod(0o500)
        self.run_script(UNINSTALL)
        self.assertEqual(self.links(self.new), {"remctl": "/usr/bin/true", "rctl": "remctl", "reminders": "remctl"})
        self.assertEqual((self.client.exists(), self.app.exists()), (False, False))

    def test_uninstall_finishes_when_the_commands_folder_cannot_be_listed(self) -> None:
        # Whether other tools still use the folder is then unknown, so it stays on PATH.
        self.install()
        (self.new / "remctl").unlink()
        (self.new / "remctl").symlink_to("/usr/bin/true")
        profile = self.home / ".zprofile"
        lines = f'# Added by the RemCTL installer\nexport PATH="$PATH:$HOME/{self.new.relative_to(self.home)}"\n'
        profile.write_text(lines)
        self.addCleanup(self.new.chmod, 0o700)
        self.new.chmod(0o100)
        self.run_script(UNINSTALL)
        self.assertEqual((self.client.exists(), self.app.exists(), profile.read_text()), (False, False, lines))

    def test_uninstall_ignores_an_empty_read_only_completions_folder(self) -> None:
        self.install()
        completions = self.client / "completions"
        for file in completions.iterdir():
            file.unlink()
        self.addCleanup(lambda: completions.exists() and completions.chmod(0o700))
        completions.chmod(0o500)
        self.run_script(UNINSTALL)
        self.assertEqual((self.client.exists(), self.app.exists()), (False, False))

    def test_a_second_recorded_copy_in_the_new_folder_is_replaced(self) -> None:
        # Before 2.7.3 the disk image could add a copy in ~/bin beside one in ~/.local/bin.
        self.make_old_default(from_2_7_2=True)
        shutil.copytree(self.old, self.new, symlinks=True)
        self.install()
        self.assert_new_layout()

    # Old files that no install record lists

    def old_files(self) -> dict[str, tuple[int, bytes]]:
        """Everything in ~/.local/bin except RemCTL's three links."""
        return {str(path.relative_to(self.new)): (path.stat().st_ino, path.read_bytes())
                for path in self.new.rglob("*") if path.is_file() and not path.is_symlink()}

    def assert_old_files_stay(self) -> None:
        """An update that fails, one that works, and an uninstall all leave them alone, without a Terminal."""
        files, before = self.old_files(), self.tree()
        self.install(fails=True, REMCTL_TEST_PUBLISH_FAIL_AT="-1")
        self.assertEqual(self.tree(), before)
        names = ", ".join(sorted(name for name in files if "__pycache__" not in name))
        said = f"Unused files from an older RemCTL stay in {self.new}: {names}\n"
        self.assertIn(said, self.install())
        self.assertEqual(self.old_files(), files)
        self.assertEqual(os.readlink(self.new / "remctl"), str(self.client / "remctl"))
        done = subprocess.run([str(self.new / "remctl"), "--version"], env=self.environment, capture_output=True, text=True, timeout=60)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assert_no_leftovers()
        self.assertIn(said, self.run_script(UNINSTALL, "--dry-run"))
        self.assertIn(said, self.run_script(UNINSTALL))
        self.assertEqual(self.old_files(), files)
        self.assertEqual((self.links(self.old), self.client.exists(), self.app.exists()), ({}, False, False))
        self.assertFalse(any(path.is_symlink() for path in self.new.iterdir()))

    def git_show(self, item: str) -> bytes:
        done = subprocess.run(["git", "cat-file", "blob", item], cwd=ROOT, capture_output=True)
        if done.returncode:
            self.skipTest(f"{item} isn't in this checkout's history")
        return done.stdout

    def test_an_old_completion_file_stays(self) -> None:
        # The file from April 2026 that stopped the first update after 2.12.0 on a real Mac.
        self.make_old_default()
        (self.new / "completions").mkdir(parents=True)
        (self.new / "completions" / "_remctl").write_bytes(self.git_show("81c8fa081ac38ca733c3600d1851528f32f8426f"))
        self.install()
        self.assert_old_files_stay()

    def test_the_rest_of_an_old_install_in_local_bin_stays(self) -> None:
        # The 1.x docs offered PREFIX="$HOME/.local". The move to ~/.local/bin asked for
        # that `remctl` to be moved away, and left the other files.
        source = self.home.parent / "1.7.1"
        source.mkdir()
        archive = subprocess.run(["git", "archive", "v1.7.1"], cwd=ROOT, capture_output=True)
        if archive.returncode:
            self.skipTest("the v1.7.1 tag is not available")
        subprocess.run(["tar", "-x", "-C", str(source)], input=archive.stdout, check=True)
        self.run_script(source / "install.sh", "--shell-completions", "none", PREFIX=str(self.home / ".local"))
        shutil.rmtree(source)
        self.make_old_default()
        self.assertIn(f"{self.new}/remctl isn't part of RemCTL", self.install(fails=True))
        (self.new / "remctl").rename(self.home / "remctl-1.7.1")
        (self.new / "__pycache__").mkdir(exist_ok=True)
        (self.new / "__pycache__" / "remctl_runtime.cpython-313.pyc").write_bytes(b"cache")
        self.assertIn("Unused files from an older RemCTL stay in", self.install())
        self.assertLessEqual({"remctl_runtime.py", "remctl-bridge", "completions/_remctl"}, set(self.old_files()))
        self.assert_old_files_stay()

    # Stopping the installer

    def stop_at(self, moment: str, number: int, *, whole_group: bool) -> tuple[int, str]:
        """Send a signal while the installer waits at `moment`: to it alone, as `kill` does, or to its group, as Ctrl-C does."""
        built = os.environ.get("REMCTL_TEST_DISTRIBUTION_APP")
        arguments = ["--prebuilt", built, "--allow-local-build"] if built else []
        process = subprocess.Popen([str(INSTALL), "--shell-completions", "none", *arguments], cwd=self.home, text=True,
                                   env={**installer_safety.check(self.environment), "REMCTL_TEST_WAIT_AT": moment, "REMCTL_TEST_WAIT_SECONDS": "2"},
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        output = ""
        for line in process.stdout:
            output += line
            if f"test wait: {moment}" in line:
                (os.killpg if whole_group else os.kill)(process.pid, number)
        return process.wait(timeout=60), output

    def test_a_signal_before_the_switch_completes_restores_everything(self) -> None:
        # Until 2.12.0, TERM here ended as a success and left backups that blocked the next install.
        self.make_old_default()
        before = self.tree()
        for number, whole_group, status in ((signal.SIGTERM, False, 143), (signal.SIGINT, False, 130), (signal.SIGINT, True, 130), (signal.SIGHUP, True, 129)):
            with self.subTest(signal=number, group=whole_group):
                code, output = self.stop_at("host", number, whole_group=whole_group)
                self.assertEqual(code, status, output)
                self.assertEqual(self.tree(), before)
                self.assert_no_leftovers()

    def test_a_signal_after_the_switch_leaves_a_complete_install(self) -> None:
        self.make_old_default()
        for number in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
            code, output = self.stop_at("commit", number, whole_group=True)
            self.assertEqual(code, 0, output)
            self.assert_new_layout()

    def test_restored_files_leave_no_stage_folders_even_if_the_old_service_stays_down(self) -> None:
        # A failed update put the files back but couldn't restart the old service, and
        # then kept its empty stage folders, one of them in the commands folder. This runs
        # the installer's real cleanup and rollback; only launchd is replaced.
        source = INSTALL.read_text()
        function = lambda name: f"{name}() {{\n" + source.split(f"\n{name}() {{\n", 1)[1].split("\n}\n", 1)[0] + "\n}"
        for fail_at, kept in (("0", False), ("1", True)):
            with self.subTest(files_restored=not kept):
                root = Path(tempfile.mkdtemp(dir=self.home))
                stages = {name: root / name for name in ("CLIENT_STAGE", "APP_STAGE", "AGENT_STAGE", "BUILD_STAGE", "BIN_STAGE")}
                for folder in stages.values():
                    folder.mkdir()
                (root / "agent.plist").touch()
                values = {**stages, "OLD_AGENT_PATH": root / "agent.plist", "APP_PATH": root / "app", "CLIENT_DIR": root / "client",
                          "BIN_DIR": root / "bin", "STAGED_HTTP_AGENT": root / "http", "JOURNAL": stages["BUILD_STAGE"] / "journal",
                          "CAPABILITY_PYTHON": sys.executable, "AGENT_LABEL": LABEL}
                command, backup = root / "remctl", root / "remctl.remctl-transaction-backup"
                command.write_text("new")
                backup.write_text("old")
                values["JOURNAL"].write_text(json.dumps({"source": str(root / "gone"), "destination": str(command),
                                                         "backup": str(backup), "existed": True}) + "\n")
                script = "\n".join([
                    "set -u; RED=; RESET=; LSREGISTER=; PREBUILT_COPY=; RECOVERY_FAILED=0; COMMITTED=0; NEW_FOLDERS=()",
                    "TRANSACTION_ACTIVE=1; SERVICE_QUIESCED=1; OLD_SERVICE_LOADED=1; CAPABILITY_SIMULATION=0",
                    f"REMCTL_TEST_ROLLBACK_FAIL_AT={fail_at}",
                    *(f"{name}='{value}'" for name, value in values.items()),
                    "stop_job() { :; }; safe_remove_socket() { :; }; job_loaded() { return 1; }; bootstrap_job() { return 1; }",
                    # The injected rollback failure is for simulations only.
                    function("rollback_publish").replace('"$CAPABILITY_SIMULATION" <<', '1 <<'), function("cleanup"), "(exit 1)", "cleanup"])
                result = subprocess.run(["/bin/bash", "-c", script], capture_output=True, text=True, timeout=30)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertIn("RECOVERY ERROR", result.stderr)
                if not kept:
                    self.assertEqual((command.read_text(), backup.exists()), ("old", False))
                    self.assertIn("background service didn't start", result.stderr)
                    self.assertIn(f"launchctl bootstrap gui/{os.getuid()} {root}/agent.plist", result.stderr)
                    self.assertIn(f"launchctl kickstart -k gui/{os.getuid()}/{LABEL}", result.stderr)
                self.assertEqual([name for name, folder in stages.items() if folder.exists() and name != "BIN_STAGE"],
                                 ["CLIENT_STAGE", "APP_STAGE", "AGENT_STAGE", "BUILD_STAGE"] if kept else [])

    # Terminal's PATH

    def test_terminal_that_finds_the_old_link_needs_no_new_line(self) -> None:
        self.make_old_default()
        for name in (".zprofile", ".bash_profile"):
            (self.home / name).write_text('export PATH="$PATH:$HOME/bin"\n')
        self.assertIn("Open a new Terminal window, then try: remctl today", self.install())
        self.assertIn("already lets Terminal find remctl", self.install("--add-to-path"))
        self.assertEqual((self.home / ".zprofile").read_text(), 'export PATH="$PATH:$HOME/bin"\n')
        self.assertIn("Try it: remctl today", self.install(PATH=f"{self.environment['PATH']}:{self.old}"))


if __name__ == "__main__":
    unittest.main()
