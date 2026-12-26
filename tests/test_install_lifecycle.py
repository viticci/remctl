from __future__ import annotations

import hashlib
import json
import os
import plistlib
import pty
import pwd
import re
import select
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

from remctl_capability_policy import PROTOCOL_VERSION
from tests import installer_safety


ROOT = Path(__file__).resolve().parents[1]
INSTALL = ROOT / "install.sh"
UNINSTALL = ROOT / "uninstall.sh"
LAUNCH_AGENT = ROOT / "remctl-capability-host-launchagent.plist"
APP_NAME = "RemCTL Capability Host.app"
LABEL = "net.macstories.remctl.capability-host"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_manifest(bin_dir: Path, relative_paths: list[str]) -> None:
    entries = {}
    for relative in relative_paths:
        path = bin_dir / relative
        if path.is_symlink():
            entries[relative] = {"type": "symlink", "target": os.readlink(path)}
        else:
            entries[relative] = {"type": "file", "sha256": sha256(path)}
    (bin_dir / ".remctl-install-manifest.json").write_text(
        json.dumps({"version": 1, "entries": entries}, sort_keys=True) + "\n"
    )
    (bin_dir / ".remctl-install-manifest.json").chmod(0o600)


@unittest.skipUnless(sys.platform == "darwin", "macOS installer test")
class InstallerLifecycleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        candidates = [Path(sys.executable)] + [
            Path(path)
            for path in (
                "/Library/Frameworks/Python.framework/Versions/3.13/bin/python3",
                "/Library/Frameworks/Python.framework/Versions/3.14/bin/python3",
                "/usr/local/bin/python3.13",
                "/usr/local/bin/python3.14",
                "/opt/homebrew/bin/python3.13",
                "/opt/homebrew/bin/python3.14",
            )
        ]
        cls.capability_python = next(
            (
                candidate.resolve()
                for candidate in candidates
                if candidate.is_file()
                and subprocess.run(
                    [str(candidate), "-I", "-S", "-c", "import sys;raise SystemExit(sys.version_info<(3,13))"],
                    check=False,
                ).returncode
                == 0
            ),
            None,
        )
        if cls.capability_python is None:
            raise unittest.SkipTest("Python 3.13+ is required")
        for tool in ("swiftc", "clang", "codesign", "plutil"):
            if shutil.which(tool) is None:
                raise unittest.SkipTest(f"{tool} is required")

    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory(prefix="rctl-", dir="/private/tmp")
        self.prefix = Path(self.temporary.name)
        self.bin = self.prefix / "bin"
        self.client = self.prefix / "Library" / "Application Support" / "RemCTL" / "Client"
        self.apps = self.prefix / "Applications"
        self.agents = self.prefix / "Library" / "LaunchAgents"
        self.config = self.prefix / "config" / "remctl"
        self.app = self.apps / APP_NAME
        self.agent = self.agents / f"{LABEL}.plist"
        self.socket = self.prefix / "Library" / "Application Support" / "RemCTL" / "capability-host.sock"
        account = tempfile.TemporaryDirectory(prefix="rctl-account-", dir="/private/tmp")
        self.addCleanup(account.cleanup)
        self.environment = installer_safety.isolated(Path(account.name))
        self.environment.update(
            {
                "PREFIX": str(self.prefix),
                "REMCTL_BIN_DIR": str(self.bin),
                "REMCTL_APP_DIR": str(self.apps),
                "REMCTL_LAUNCH_AGENT_DIR": str(self.agents),
                "REMCTL_CONFIG_DIR": str(self.config),
                "REMCTL_SKIP_LAUNCHSERVICES": "1",
                "REMCTL_CAPABILITY_PYTHON": str(self.capability_python),
                "REMCTL_CODESIGN_IDENTITY": "-",
                "PYTHONDONTWRITEBYTECODE": "1",
                "TMPDIR": str(self.prefix / "tmp"),
            }
        )
        (self.prefix / "tmp").mkdir()

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def run_script(
        self,
        script: Path,
        *arguments: str,
        environment: dict[str, str] | None = None,
        check: bool = True,
    ) -> subprocess.CompletedProcess[str]:
        result = subprocess.run(
            [str(script), *arguments],
            cwd=ROOT,
            env=environment or self.environment if "--dry-run" in arguments else installer_safety.check(environment or self.environment),
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=90,
            check=False,
        )
        if check and result.returncode != 0:
            self.fail(
                f"{script.name} exited {result.returncode}\n"
                f"--- captured output ---\n{result.stdout}"
            )
        return result

    def assert_no_backups(self) -> None:
        backups = list(self.prefix.rglob("*.remctl-transaction-backup"))
        self.assertEqual(backups, [])

    def test_help_and_terminal_guidance_distinguish_host_permissions(self) -> None:
        install_help = self.run_script(INSTALL, "--help").stdout
        uninstall_help = self.run_script(UNINSTALL, "--help").stdout
        install_source = INSTALL.read_text()
        uninstall_source = UNINSTALL.read_text()

        self.assertIn("default downloads the notarized release", install_help)
        self.assertIn("no Apple account or paid membership", install_help)
        self.assertIn("Both include Python", install_help)
        self.assertIn("guided setup in an interactive terminal", install_help)
        self.assertIn("after an authorized upgrade/reinstall", install_help)
        self.assertIn("Reminders, and Automation", uninstall_help)
        self.assertIn("First capability-host install: run", install_source)
        self.assertIn("remctl onboard", install_source)
        self.assertIn("opens the exact-host Full Disk Access guide only if needed", install_source)
        self.assertIn("If you change Full Disk Access", install_source)
        self.assertIn("restart the host", install_source)
        self.assertIn("then run '$BIN_DIR/remctl doctor'", install_source)
        self.assertIn("Upgrade/reinstall complete", install_source)
        self.assertIn("existing permission grants remain valid", install_source)
        self.assertIn("only to reopen or repair the exact-host Full Disk Access guide", install_source)
        self.assertIn("remctl permissions full-disk-access", install_source)
        self.assertIn("Resolve the reported checks", install_source)
        self.assertIn("Full Disk Access, Reminders, and Automation grants were not reset", uninstall_source)

    def test_custom_prefix_agent_migrates_and_rolls_back(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        legacy = self.agent
        original = legacy.read_bytes()
        environment = self.environment.copy()
        environment["HOME"] = str(self.prefix / "home")
        environment.pop("REMCTL_LAUNCH_AGENT_DIR")
        destination = Path(environment["HOME"]) / "Library/LaunchAgents" / f"{LABEL}.plist"
        destination.parent.mkdir(parents=True)
        new_backup = Path(str(destination) + ".remctl-transaction-backup")
        new_backup.write_bytes(original)
        blocked = self.run_script(UNINSTALL, "--keep-config", environment=environment, check=False)
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn("Unresolved installer backup", blocked.stdout)
        self.assertTrue(self.app.exists())
        self.assertEqual(legacy.read_bytes(), original)
        new_backup.unlink()
        self.run_script(UNINSTALL, "--dry-run", "--keep-config", environment=environment)

        # Matching label/arguments alone must not authorize a different program.
        modified = plistlib.loads(original)
        modified["Program"] = "/bin/sh"
        modified_bytes = plistlib.dumps(modified)
        legacy.write_bytes(modified_bytes)
        for script in (INSTALL, UNINSTALL):
            refused = self.run_script(script, environment=environment, check=False)
            self.assertNotEqual(refused.returncode, 0)
            self.assertEqual(legacy.read_bytes(), modified_bytes)
            self.assertTrue(self.app.exists())
        legacy.write_bytes(original)

        # An unrelated file at the old path must never be adopted or removed.
        legacy.write_text("foreign plist")
        refused = self.run_script(INSTALL, "--shell-completions", "none", environment=environment, check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("Refusing to migrate", refused.stdout)
        self.assertEqual(legacy.read_text(), "foreign plist")
        legacy.write_bytes(original)

        failed_env = dict(environment, REMCTL_TEST_PUBLISH_FAIL_AT="3")
        failed = self.run_script(INSTALL, "--shell-completions", "none", environment=failed_env, check=False)
        self.assertNotEqual(failed.returncode, 0)
        self.assertEqual(legacy.read_bytes(), original)
        self.assertFalse(destination.exists())
        self.assert_installed_contract()
        self.assert_no_backups()

        self.run_script(INSTALL, "--shell-completions", "none", environment=environment)
        self.assertFalse(legacy.exists())
        self.agent = destination
        self.assert_installed_contract()
        self.assert_no_backups()
        # A committed migration can still leave an old-plist backup if cleanup stops.
        old_backup = Path(str(legacy) + ".remctl-transaction-backup")
        old_backup.write_bytes(original)
        for script in (INSTALL, UNINSTALL):
            blocked = self.run_script(script, environment=environment, check=False)
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn("backup", blocked.stdout)
            self.assertTrue(self.app.exists())
            self.assertTrue(destination.exists())
            self.assertTrue(old_backup.exists())
        old_backup.unlink()
        self.run_script(UNINSTALL, "--keep-config", environment=environment)
        self.assertFalse(destination.exists())
        self.assertFalse(self.app.exists())

    def test_simulation_cannot_use_real_home_launchagents_by_default(self) -> None:
        environment = self.environment.copy()
        environment.pop("REMCTL_LAUNCH_AGENT_DIR")
        for script in (INSTALL, UNINSTALL):
            result = self.run_script(script, environment=environment, check=False)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("requires a LaunchAgent directory under PREFIX", result.stdout)
        self.assertFalse(self.app.exists())

    def test_simulation_rejects_dotdot_and_symlink_agent_escapes(self) -> None:
        with tempfile.TemporaryDirectory(prefix="rctl-outside-", dir="/private/tmp") as tmp:
            outside = Path(tmp)
            link = self.prefix / "agent-link"
            link.symlink_to(outside, target_is_directory=True)
            paths = (self.prefix / ".." / outside.name / "LaunchAgents", link / "LaunchAgents")
            for path in paths:
                environment = dict(self.environment, REMCTL_LAUNCH_AGENT_DIR=str(path))
                for script in (INSTALL, UNINSTALL):
                    result = self.run_script(script, environment=environment, check=False)
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("after resolving symlinks", result.stdout)
                self.assertFalse((outside / "LaunchAgents").exists())
            # Another spelling of the account's real home must not pass as a test folder.
            real_home = Path(pwd.getpwuid(os.getuid()).pw_dir)
            home_link = self.prefix / "home-link"
            home_link.symlink_to(real_home, target_is_directory=True)
            environment = dict(self.environment, PREFIX=str(home_link), HOME=str(real_home),
                               REMCTL_LAUNCH_AGENT_DIR=str(home_link / "LaunchAgents"))
            result = self.run_script(INSTALL, "--dry-run", environment=environment, check=False)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("after resolving symlinks", result.stdout)
            self.assertFalse(self.app.exists())

    def test_custom_prefix_reinstall_repairs_missing_legacy_agent(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        backup = Path(str(self.agent) + ".remctl-transaction-backup")
        self.agent.rename(backup)
        environment = self.environment.copy()
        environment["HOME"] = str(self.prefix / "home")
        environment.pop("REMCTL_LAUNCH_AGENT_DIR")
        blocked = self.run_script(INSTALL, "--shell-completions", "none", environment=environment, check=False)
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn("Stale transaction backup", blocked.stdout)
        self.assertIn("to the Trash, then run the installer again", blocked.stdout)
        self.assertTrue(backup.exists())
        backup.unlink()
        self.run_script(UNINSTALL, "--dry-run", "--keep-config", environment=environment)
        self.run_script(INSTALL, "--shell-completions", "none", environment=environment)
        self.agent = Path(environment["HOME"]) / "Library/LaunchAgents" / f"{LABEL}.plist"
        self.assert_installed_contract()
        self.run_script(UNINSTALL, "--keep-config", environment=environment)
        self.assertFalse(self.agent.exists())

    def test_uninstall_removes_nothing_if_an_old_custom_launchagents_folder_is_read_only(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        environment = dict(self.environment, HOME=str(self.prefix / "home"))
        environment.pop("REMCTL_LAUNCH_AGENT_DIR")
        # The folder a newer install would use can be written; the LaunchAgent isn't there.
        (self.prefix / "home" / "Library" / "LaunchAgents").mkdir(parents=True)
        before = self.snapshot()
        self.addCleanup(lambda: self.agents.exists() and self.agents.chmod(0o700))
        self.agents.chmod(0o500)
        refused = self.run_script(UNINSTALL, "--keep-config", environment=environment, check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn(f"Nothing was removed: RemCTL has files in {self.agents}", refused.stdout)
        self.assertEqual(self.snapshot(), before)
        self.agents.chmod(0o700)
        self.run_script(UNINSTALL, "--keep-config", environment=environment)
        self.assertFalse(self.agent.exists())

    def test_stale_backup_error_prints_a_command_that_clears_every_leftover(self) -> None:
        """An interrupted install leaves backups in four folders, some in
        client/completions. Clearing only the folders' top level still failed."""
        self.run_script(INSTALL, "--shell-completions", "none")
        completion = sorted((self.client / "completions").iterdir())[0]
        leftovers = [self.bin / "rctl", self.client / "remctl_runtime.py", completion, self.app, self.agent]
        for path in leftovers:
            backup = Path(str(path) + ".remctl-transaction-backup")
            if path.is_symlink():
                backup.symlink_to(os.readlink(path))
            elif path.is_dir():
                shutil.copytree(path, backup, symlinks=True)
            else:
                shutil.copy2(path, backup)
        blocked = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(blocked.returncode, 0)
        command = next(line for line in blocked.stdout.splitlines() if line.startswith("find "))
        home = tempfile.TemporaryDirectory(prefix="rctl-home-", dir="/private/tmp")
        self.addCleanup(home.cleanup)
        trash = Path(home.name) / ".Trash"
        trash.mkdir()
        # Pasted into Terminal, whose shell is zsh.
        subprocess.run(["/bin/zsh", "-f", "-c", command], env=dict(self.environment, HOME=str(trash.parent)), check=True)
        self.assert_no_backups()
        self.assertEqual(len(list(trash.iterdir())), len(leftovers))
        self.run_script(INSTALL, "--shell-completions", "none")
        self.assert_installed_contract()

    def test_custom_prefix_new_install_uses_home_launchagents(self) -> None:
        environment = self.environment.copy()
        environment["HOME"] = str(self.prefix / "home")
        environment.pop("REMCTL_LAUNCH_AGENT_DIR")
        self.run_script(INSTALL, "--shell-completions", "none", environment=environment)
        self.assertFalse(self.agent.exists())
        self.agent = Path(environment["HOME"]) / "Library/LaunchAgents" / f"{LABEL}.plist"
        self.assert_installed_contract()
        self.run_script(UNINSTALL, "--keep-config", environment=environment)
        self.assertFalse(self.agent.exists())

    def test_bootstrap_rejects_doctor_before_install_work(self) -> None:
        result = self.run_script(INSTALL, "--bootstrap", "--doctor", check=False)

        self.assertEqual(result.returncode, 2)
        self.assertIn("--bootstrap and --doctor cannot be combined", result.stdout)
        self.assertIn("remctl onboard", result.stdout)
        self.assertIn("complete any Full Disk Access step", result.stdout)
        self.assertFalse(self.bin.exists())
        self.assertFalse(self.app.exists())
        self.assertFalse(self.agent.exists())
        self.assertFalse(self.config.exists())

    def test_launchagent_template_runs_at_the_priority_of_an_app(self) -> None:
        with LAUNCH_AGENT.open("rb") as handle:
            agent = plistlib.load(handle)
        # Without it, a busy Mac keeps every read waiting for a processor.
        self.assertEqual(agent["ProcessType"], "Interactive")
        self.assertEqual(agent["Label"], LABEL)
        self.assertEqual(
            agent["ProgramArguments"],
            [
                "__REMCTL_CAPABILITY_HOST__",
                "--run-capability-host",
                "--socket",
                "__REMCTL_CAPABILITY_HOST_SOCKET__",
            ],
        )
        self.assertIs(agent["RunAtLoad"], True)
        self.assertIs(agent["KeepAlive"], True)
        self.assertEqual(agent["LimitLoadToSessionType"], "Aqua")
        self.assertEqual(agent["Umask"], 0o77)
        self.assertEqual(agent["StandardOutPath"], "/dev/null")
        self.assertEqual(agent["StandardErrorPath"], "/dev/null")

    def assert_installed_contract(self) -> None:
        host = self.app / "Contents" / "MacOS" / "RemCTL Capability Host"
        resources = self.app / "Contents" / "Resources"
        self.assertTrue(host.is_file())
        self.assertTrue(os.access(host, os.X_OK))
        self.assertTrue((resources / "CapabilityRuntime" / "bin" / "remctl-bridge").is_file())
        self.assertTrue((resources / "CapabilityRuntime" / "bin" / "remctl-private").is_file())
        for path in (".agents/plugins/marketplace.json", "plugins/remctl/plugin.json",
                     "plugins/remctl/mcp.json", "plugins/claude-code/hooks/register.tsx"):
            self.assertEqual((resources / path).read_bytes(), (ROOT / path).read_bytes())
        self.assertEqual(
            (resources / "remctl-capability-python-path").read_text().strip(),
            str(self.capability_python),
        )
        self.assertEqual(
            (resources / "remctl-capability-host-socket-path").read_text().strip(),
            str(self.socket),
        )
        self.assertEqual(
            (resources / "remctl-capability-host-launch-agent-path").read_text().strip(),
            str(self.agent),
        )
        self.assertEqual(
            (resources / "remctl-capability-host-launch-agent-path").stat().st_mode & 0o777,
            0o644,
        )
        runtime_manifest = json.loads(
            (resources / "remctl-capability-runtime.json").read_text(encoding="utf-8")
        )
        self.assertEqual(runtime_manifest["protocolVersion"], PROTOCOL_VERSION)
        subprocess.run(
            ["codesign", "--verify", "--deep", "--strict", str(self.app)],
            check=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=10,
        )
        with (self.app / "Contents" / "Info.plist").open("rb") as handle:
            info = plistlib.load(handle)
        self.assertEqual(info["CFBundleIdentifier"], LABEL)
        self.assertIs(info["LSUIElement"], True)
        self.assertNotIn("LSBackgroundOnly", info)
        with self.agent.open("rb") as handle:
            agent = plistlib.load(handle)
        self.assertEqual(self.agent.stat().st_mode & 0o777, 0o644)
        self.assertEqual(agent["Label"], LABEL)
        self.assertEqual(
            agent["ProgramArguments"],
            [str(host), "--run-capability-host", "--socket", str(self.socket)],
        )
        # Since 2.7.3 the commands folder holds only the three commands (#86).
        self.assertEqual(sorted(os.listdir(self.bin)), ["rctl", "remctl", "reminders"])
        self.assertEqual(os.readlink(self.bin / "remctl"), str(self.client / "remctl"))
        self.assertEqual(os.readlink(self.bin / "rctl"), "remctl")
        self.assertEqual(os.readlink(self.bin / "reminders"), "remctl")
        self.assertEqual(self.client.parent.stat().st_mode & 0o777, 0o700)
        self.assertEqual((self.client / ".remctl-capability-host-app").stat().st_mode & 0o777, 0o600)
        manifest = json.loads((self.client / ".remctl-install-manifest.json").read_text())
        self.assertEqual(manifest["version"], 2)
        self.assertEqual(manifest["binDir"], str(self.bin))
        self.assertEqual(manifest["bin"]["rctl"], {"type": "symlink", "target": "remctl"})
        self.assertEqual(manifest["bin"]["remctl"], {"type": "symlink", "target": str(self.client / "remctl")})
        self.assertEqual(manifest["entries"]["remctl"]["type"], "file")
        for name in ("_remctl", "_rctl", "_reminders"):
            self.assertTrue((self.client / "completions" / name).is_file())
        version = subprocess.run([str(self.bin / "rctl"), "--version"], env=self.environment,
                                 capture_output=True, text=True, timeout=30, check=False)
        self.assertEqual(version.returncode, 0, version.stderr)

    def test_staged_install_idempotence_rollback_and_uninstall(self) -> None:
        # Dry-run performs the expensive build and strict signature check but
        # does not publish an app, LaunchAgent, or CLI.
        dry = self.run_script(INSTALL, "--bootstrap", "--dry-run", "--shell-completions", "none")
        self.assertIn("Dry run complete", dry.stdout)
        self.assertFalse(self.app.exists())
        self.assertFalse(self.agent.exists())
        self.assertFalse((self.bin / "remctl").exists())

        first_install = self.run_script(INSTALL, "--bootstrap", "--shell-completions", "none")
        self.assertIn("First capability-host install", first_install.stdout)
        self.assertIn("remctl onboard", first_install.stdout)
        self.assertNotIn("existing permission grants remain valid", first_install.stdout)
        self.assert_installed_contract()
        self.assert_no_backups()
        self.assertTrue(self.config.is_dir())

        # A requested stable identity must fail before publication and must not
        # silently fall back to an ad-hoc signature.
        old_host = sha256(self.app / "Contents" / "MacOS" / "RemCTL Capability Host")
        old_cli = sha256(self.bin / "remctl")
        invalid_identity = self.environment.copy()
        invalid_identity["REMCTL_CODESIGN_IDENTITY"] = "RemCTL Installer Invalid Identity"
        failed_sign = self.run_script(
            INSTALL,
            "--bootstrap",
            "--shell-completions",
            "none",
            environment=invalid_identity,
            check=False,
        )
        self.assertNotEqual(failed_sign.returncode, 0)
        self.assertEqual(sha256(self.app / "Contents" / "MacOS" / "RemCTL Capability Host"), old_host)
        self.assertEqual(sha256(self.bin / "remctl"), old_cli)

        # Reinstalling the same generation is supported and leaves no backup
        # files or staging directories behind.
        reinstall = self.run_script(INSTALL, "--bootstrap", "--shell-completions", "none")
        self.assertIn("Upgrade/reinstall complete", reinstall.stdout)
        self.assertIn("existing permission grants remain valid", reinstall.stdout)
        self.assertNotIn("First capability-host install", reinstall.stdout)
        self.assert_installed_contract()
        self.assert_no_backups()

        # Make the installed generation distinguishable, then inject a failure
        # after several renames. The journal must restore that exact generation.
        runtime = self.client / "remctl_runtime.py"
        old_runtime = sha256(runtime)
        old_host = sha256(self.app / "Contents" / "MacOS" / "RemCTL Capability Host")
        injected = self.environment.copy()
        injected["REMCTL_TEST_PUBLISH_FAIL_AT"] = "5"
        failed_publish = self.run_script(
            INSTALL,
            "--bootstrap",
            "--shell-completions",
            "none",
            environment=injected,
            check=False,
        )
        self.assertNotEqual(failed_publish.returncode, 0)
        self.assertEqual(sha256(runtime), old_runtime)
        self.assertEqual(sha256(self.app / "Contents" / "MacOS" / "RemCTL Capability Host"), old_host)
        self.assert_no_backups()

        uninstall_dry = self.run_script(UNINSTALL, "--dry-run", "--keep-config")
        self.assertIn("Dry run complete", uninstall_dry.stdout)
        self.assertTrue(self.app.exists())
        self.assertTrue((self.bin / "remctl").exists())

        self.run_script(UNINSTALL, "--keep-config")
        self.assertFalse(self.app.exists())
        self.assertFalse(self.agent.exists())
        self.assertFalse((self.bin / "remctl").exists())
        self.assertFalse((self.bin / "rctl").exists())
        self.assertFalse((self.bin / "reminders").exists())
        self.assertFalse(self.client.exists())
        self.assertTrue(self.config.is_dir())

    def test_closing_the_terminal_window_mid_upgrade_restores_the_previous_install(self) -> None:
        """Closing Terminal during the host wait sends HUP. Untrapped, the installer
        skipped its rollback: rctl and reminders were gone, and the backups it left
        blocked every later install."""
        self.run_script(INSTALL, "--shell-completions", "none")
        installed = [self.app, self.agent, self.bin / "remctl", self.bin / "rctl", self.bin / "reminders"]
        # A rollback moves the previous files back, so they keep their inodes.
        before = {path: path.lstat().st_ino for path in installed}
        pid_file = self.prefix / "installer.pid"
        # Another process owns the terminal, as login does in Terminal. macOS cuts
        # the installer off from it when that process exits, which a pipe never shows.
        owner = "import subprocess, sys; p = subprocess.Popen(sys.argv[2:]); open(sys.argv[1], 'w').write(str(p.pid)); p.wait()"
        command = [sys.executable, "-c", owner, str(pid_file), str(INSTALL), "--shell-completions", "none"]
        pid, window = pty.fork()
        if pid == 0:
            os.chdir(ROOT)
            os.execve(sys.executable, command, dict(installer_safety.check(self.environment), REMCTL_TEST_WAIT_AT="host"))
        output, deadline = b"", time.monotonic() + 120
        while b"test wait" not in output:
            ready, _, _ = select.select([window], [], [], max(0, deadline - time.monotonic()))
            try:
                chunk = os.read(window, 4096) if ready else b""
            except OSError:
                chunk = b""
            self.assertTrue(chunk, output.decode(errors="replace"))
            output += chunk
        os.close(window)
        os.waitpid(pid, 0)
        installer = int(pid_file.read_text())
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            try:
                os.kill(installer, 0)
            except ProcessLookupError:
                break
            time.sleep(0.05)
        self.assert_no_backups()
        self.assertEqual({path: path.lstat().st_ino for path in installed}, before)
        self.run_script(INSTALL, "--shell-completions", "none")

    def test_first_install_transport_health_does_not_run_slow_permission_status(self) -> None:
        source = INSTALL.read_text()
        function = source.split("transport_available() {", 1)[1].split("\n}", 1)[0]
        self.assertIn("remctl_broker.ping(timeout=10)", function)
        self.assertNotIn("remctl_broker.status", function)
        self.assertIn("wait_for_transport", source)

        self.bin.mkdir()
        ping_marker = self.prefix / "ping-called"
        status_marker = self.prefix / "status-called"
        (self.bin / "remctl_broker.py").write_text(
            "import os, time\n"
            "from pathlib import Path\n"
            "def ping(*, timeout):\n"
            "    Path(os.environ['PING_MARKER']).write_text(str(timeout))\n"
            f"    return {{'status': 'ok', 'protocolVersion': {PROTOCOL_VERSION!r}}}\n"
            "def status(*, timeout):\n"
            "    Path(os.environ['STATUS_MARKER']).write_text(str(timeout))\n"
            "    time.sleep(5)\n",
            encoding="utf-8",
        )
        command = re.search(r"-c '([^']+)'", function)
        self.assertIsNotNone(command)
        environment = self.environment.copy()
        environment.update(
            {"PING_MARKER": str(ping_marker), "STATUS_MARKER": str(status_marker)}
        )
        result = subprocess.run(
            [sys.executable, "-I", "-S", "-c", command.group(1), str(self.bin)],
            env=environment,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=2,
            check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(ping_marker.read_text(), "10")
        self.assertFalse(status_marker.exists())

    def test_transport_check_finds_the_broker_of_a_rolled_back_272_install(self) -> None:
        # A failed upgrade from 2.7.2 restores the old layout, broker in bin, and
        # the installer then checks that the old host answers again.
        function = INSTALL.read_text().split("transport_available() {", 1)[1].split("\n}", 1)[0]
        for layout in ("bin", "client"):
            with self.subTest(layout=layout):
                root = self.prefix / layout
                commands, client = root / "bin", root / "Client"
                commands.mkdir(parents=True)
                client.mkdir()
                broker = (commands if layout == "bin" else client) / "remctl_broker.py"
                marker = root / "pinged"
                broker.write_text(f"def ping(*, timeout):\n    open({str(marker)!r}, 'w').write({layout!r})\n")
                script = (f"transport_available() {{{function}\n}}\n"
                          f"OLD_BIN_DIR={str(commands)!r}; CLIENT_DIR={str(client)!r}; APP_PATH=/nonexistent; SOCKET_PATH=/nonexistent\n"
                          f"CAPABILITY_PYTHON={sys.executable!r}\ntransport_available\n")
                result = subprocess.run(["/bin/bash", "-c", script], capture_output=True, text=True, timeout=30)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(marker.read_text(), layout)

    def test_unowned_root_and_stale_backup_fail_closed(self) -> None:
        self.bin.mkdir()
        self.config.mkdir(parents=True)
        unrelated = self.bin / "remctl"
        unrelated.write_text("unrelated")
        settings = self.config / "settings.json"
        settings.write_text("{}")
        result = self.run_script(UNINSTALL, check=False)
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(unrelated.read_text(), "unrelated")
        self.assertEqual(settings.read_text(), "{}")

        backup = self.bin / "remctl.remctl-transaction-backup"
        backup.write_text("recovery generation")
        blocked = self.run_script(UNINSTALL, check=False)
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn("Unresolved installer backup", blocked.stdout)
        self.assertIn("to the Trash, then run the uninstaller again", blocked.stdout)
        self.assertEqual(backup.read_text(), "recovery generation")

    def test_installer_and_uninstaller_refuse_modified_manifest_artifact(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        for relative in (
            "remctl",
            "remctl-private",
            "completions/_remctl",
        ):
            path = self.client / relative
            original = path.read_bytes()
            original_mode = path.stat().st_mode & 0o777
            path.write_bytes(b"foreign replacement\n")
            blocked = self.run_script(UNINSTALL, "--keep-config", check=False)
            self.assertNotEqual(blocked.returncode, 0, relative)
            self.assertEqual(path.read_bytes(), b"foreign replacement\n", relative)
            path.write_bytes(original)
            path.chmod(original_mode)

        # The command itself must stay RemCTL's link into the client folder.
        command = self.bin / "remctl"
        command.unlink()
        command.write_text("foreign command\n")
        blocked = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(blocked.returncode, 0)
        self.assertIn(f"Ownership mismatch: {command}", blocked.stdout)
        self.assertEqual(command.read_text(), "foreign command\n")
        command.unlink()
        command.symlink_to(self.client / "remctl")

        foreign = self.client / "remctl_runtime.py"
        foreign.write_text("# foreign replacement\n")

        reinstall = self.run_script(
            INSTALL, "--shell-completions", "none", check=False
        )
        self.assertNotEqual(reinstall.returncode, 0)
        self.assertIn("Nothing was changed", reinstall.stdout)
        self.assertIn("changed since RemCTL installed them", reinstall.stdout)
        self.assertIn(f"Ownership mismatch: {foreign}", reinstall.stdout)
        self.assertEqual(foreign.read_text(), "# foreign replacement\n")

        uninstall = self.run_script(UNINSTALL, "--keep-config", check=False)
        self.assertNotEqual(uninstall.returncode, 0)
        self.assertIn("don't match its install record", uninstall.stdout)
        self.assertEqual(foreign.read_text(), "# foreign replacement\n")
        self.assertTrue(self.app.exists())

    def test_changed_files_moved_out_of_bin_no_longer_block_reinstall_or_uninstall(self) -> None:
        # Issue #84: the installer said to move changed files out of bin, then
        # reported the moved files as mismatches because the manifest still listed them.
        self.run_script(INSTALL, "--shell-completions", "none")
        changed = self.client / "remctl_runtime.py"
        changed.write_text("# edited by hand\n")

        refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("remctl_runtime.py", refused.stdout)
        self.assertIn("Nothing was changed", refused.stdout)
        self.assertEqual(changed.read_text(), "# edited by hand\n")

        changed.rename(self.prefix / "moved-out.py")
        (self.client / "remctl-private").unlink()
        uninstall_dry = self.run_script(UNINSTALL, "--dry-run", "--keep-config")
        self.assertIn("would remove", uninstall_dry.stdout)
        self.run_script(INSTALL, "--shell-completions", "none")
        self.assert_installed_contract()

    def test_changed_files_move_to_the_trash_after_a_yes_in_terminal(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        changed = self.client / "remctl_runtime.py"
        changed.write_text("# edited by hand\n")
        status, output = self.run_in_terminal(
            "--shell-completions", "none", answer="y", prompt=b"Move them to the Trash"
        )
        self.assertEqual(status, 0, output)
        self.assert_installed_contract()
        self.assertNotEqual(changed.read_text(), "# edited by hand\n")

    def test_only_recorded_files_that_changed_are_asked_about(self) -> None:
        # An old file that no record lists stays, also when another one goes to the Trash.
        self.run_script(INSTALL, "--shell-completions", "none")
        old = self.bin / "completions" / "_remctl"
        old.parent.mkdir()
        old.write_text("# from an older RemCTL\n")
        changed = self.client / "remctl_runtime.py"
        changed.write_text("# edited by hand\n")
        refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn(f"These RemCTL files changed since RemCTL installed them:\033[0m\n  {changed}\n", refused.stdout)
        status, output = self.run_in_terminal("--shell-completions", "none", answer="y", prompt=b"Move them to the Trash")
        self.assertEqual(status, 0, output)
        self.assertEqual(len(list((self.prefix / ".Trash").iterdir())), 1)
        self.assertEqual(old.read_text(), "# from an older RemCTL\n")
        # With the old folder's own record there, its files are checked as before.
        record = self.bin / ".remctl-install-manifest.json"
        record.write_text(json.dumps({"version": 1, "entries": {}}))
        record.chmod(0o600)
        refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn(f"  {old}\n", refused.stdout)

    def test_a_failed_upgrade_puts_changed_files_back_and_a_finished_one_moves_them_to_the_trash(self) -> None:
        # The yes used to empty the old folder right away, so a later failure left the old command broken.
        self.make_legacy_2x_install()
        changed = self.bin / "remctl_runtime.py"
        changed.write_text(changed.read_text() + "# edited by hand\n")
        # The same name in the other folder: both edits must reach the Trash.
        self.client.mkdir(parents=True)
        (self.client / "remctl_runtime.py").write_text("# another edit\n")
        before = self.snapshot()
        self.environment["REMCTL_TEST_PUBLISH_FAIL_AT"] = "-1"
        status, output = self.run_in_terminal("--shell-completions", "none", answer="y", prompt=b"Move them to the Trash")
        self.assertNotEqual(status, 0, output)
        self.assertEqual(self.snapshot(), before)
        del self.environment["REMCTL_TEST_PUBLISH_FAIL_AT"]
        status, output = self.run_in_terminal("--shell-completions", "none", answer="y", prompt=b"Move them to the Trash")
        self.assertEqual(status, 0, output)
        self.assertIn("Moved the old files to the Trash.", output)
        kept = sorted((self.prefix / ".Trash").glob("remctl_runtime.py.remctl-old-*"), key=lambda path: path.read_text())
        self.assertEqual([path.read_text().splitlines()[-1] for path in kept], ["# edited by hand", "# another edit"])
        self.assertFalse(changed.exists())
        self.assert_installed_contract()
        self.assert_no_backups()

    def make_legacy_2x_install(self) -> None:
        """Turn a fresh install into the layout RemCTL 2.0 through 2.7.2 left: every file in bin."""
        self.run_script(INSTALL, "--shell-completions", "none")
        (self.bin / "remctl").unlink()
        for path in sorted(self.client.rglob("*")):
            relative = path.relative_to(self.client)
            if path.is_file() and relative.name != ".remctl-install-manifest.json":
                (self.bin / relative).parent.mkdir(parents=True, exist_ok=True)
                path.rename(self.bin / relative)
        shutil.rmtree(self.client)
        write_manifest(self.bin, sorted(
            str(path.relative_to(self.bin)) for path in self.bin.rglob("*")
            if path.is_file() or path.is_symlink()))

    def snapshot(self) -> dict[str, str]:
        """Every file and link under the prefix, except the installer's temp folder."""
        state = {}
        for path in sorted(self.prefix.rglob("*")):
            if path.is_relative_to(self.prefix / "tmp") or path.is_dir() and not path.is_symlink():
                continue
            state[str(path.relative_to(self.prefix))] = (
                "-> " + os.readlink(path) if path.is_symlink() else sha256(path))
        return state

    def test_272_layout_moves_into_the_client_folder_and_rolls_back_whole(self) -> None:
        # #86: upgrades leave only the three commands in bin, and a failure
        # anywhere in the publish restores the old layout exactly.
        self.make_legacy_2x_install()
        (self.bin / "__pycache__").mkdir()
        (self.bin / "__pycache__" / "remctl_mcp.cpython-313.pyc").write_bytes(b"cache")
        before = self.snapshot()
        self.assertIn("bin/remctl_mcp.py", before)
        for fail_at in ("4", "40"):
            injected = dict(self.environment, REMCTL_TEST_PUBLISH_FAIL_AT=fail_at)
            failed = self.run_script(INSTALL, "--shell-completions", "none", environment=injected, check=False)
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn("injected publish failure", failed.stdout)
            self.assertEqual(self.snapshot(), before, fail_at)
            self.assertFalse(self.client.exists(), fail_at)
            self.assert_no_backups()
        upgraded = self.run_script(INSTALL, "--shell-completions", "none")
        # Servers started before the upgrade read the card page from bin.
        self.assertIn("Quit and reopen Claude Desktop", upgraded.stdout)
        self.assert_installed_contract()
        self.assert_no_backups()
        self.assertFalse((self.bin / "__pycache__").exists())
        again = self.run_script(INSTALL, "--shell-completions", "none")
        self.assertNotIn("Quit and reopen", again.stdout)
        self.run_script(UNINSTALL, "--keep-config")
        self.assertEqual(os.listdir(self.bin), [])
        self.assertFalse(self.client.exists())

    def test_upgrade_and_uninstall_without_a_location_reuse_the_installed_one(self) -> None:
        # #86: the disk image's installer passes no PREFIX; it must not add a
        # second copy beside a custom install, in either layout.
        self.make_legacy_2x_install()
        located = {key: value for key, value in self.environment.items()
                   if key not in {"PREFIX", "REMCTL_BIN_DIR", "REMCTL_APP_DIR"}}
        upgraded = self.run_script(INSTALL, "--shell-completions", "none", environment=located)
        self.assertIn(f"commands in {self.bin}", upgraded.stdout)
        self.assert_installed_contract()
        custom = self.prefix / "tools"
        moved = dict(self.environment, REMCTL_BIN_DIR=str(custom))
        self.run_script(INSTALL, "--shell-completions", "none", environment=moved)
        self.assertEqual(os.listdir(self.bin), [])
        self.bin = custom
        self.assert_installed_contract()
        again = self.run_script(INSTALL, "--shell-completions", "none", environment=located)
        self.assertIn(f"commands in {custom}", again.stdout)
        self.assert_installed_contract()
        # The same folder spelled differently is not a move: the commands stay.
        alias = self.prefix / "tools-link"
        alias.symlink_to(custom)
        for spelling in (f"{custom}/", str(alias), str(self.prefix / "TOOLS")):
            self.run_script(INSTALL, "--shell-completions", "none", environment=dict(self.environment, REMCTL_BIN_DIR=spelling))
            self.assertEqual(sorted(os.listdir(custom)), ["rctl", "remctl", "reminders"], spelling)
            self.assertEqual(os.readlink(custom / "remctl"), str(self.client / "remctl"), spelling)
        self.run_script(INSTALL, "--shell-completions", "none", environment=moved)
        self.assert_installed_contract()
        self.assertFalse((self.prefix / "bin" / "remctl").exists())
        self.run_script(UNINSTALL, "--keep-config", environment=located)
        self.assertEqual(os.listdir(custom), [])
        self.assertFalse(self.client.exists())
        self.assertFalse(self.app.exists())

    def test_old_custom_commands_folder_on_path_is_upgraded_in_place(self) -> None:
        # #86: a 2.7.2 install with REMCTL_BIN_DIR outside PREFIX has no record of
        # that folder; its marker naming the app finds it on PATH.
        self.bin = self.prefix / "mybin"
        self.environment["REMCTL_BIN_DIR"] = str(self.bin)
        self.make_legacy_2x_install()
        located = {key: value for key, value in self.environment.items()
                   if key not in {"PREFIX", "REMCTL_BIN_DIR", "REMCTL_APP_DIR"}}
        located["PATH"] = f"{self.bin}:{self.environment['PATH']}"
        # The uninstaller finds it the same way.
        removed = self.run_script(UNINSTALL, "--dry-run", "--keep-config", environment=located)
        self.assertIn(str(self.bin / "remctl_mcp.py"), removed.stdout)
        upgraded = self.run_script(INSTALL, "--shell-completions", "none", environment=located)
        self.assertIn(f"commands in {self.bin}", upgraded.stdout)
        self.assert_installed_contract()
        self.assertFalse((self.prefix / "bin").exists())

    def test_unreadable_install_record_is_repaired_after_a_yes_in_terminal(self) -> None:
        # The record's files go to the Trash after a yes; the links it described
        # point only into the client folder and must not block the reinstall.
        self.run_script(INSTALL, "--shell-completions", "none")
        record = self.client / ".remctl-install-manifest.json"
        record.chmod(0o644)
        refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn(str(record), refused.stdout)
        self.assertNotIn(str(self.bin / "remctl"), refused.stdout)
        status, output = self.run_in_terminal(
            "--shell-completions", "none", answer="y", prompt=b"Move them to the Trash"
        )
        self.assertEqual(status, 0, output)
        self.assert_installed_contract()
        # The same repair when the remctl link is gone too.
        record.chmod(0o644)
        (self.bin / "remctl").unlink()
        status, output = self.run_in_terminal(
            "--shell-completions", "none", answer="y", prompt=b"Move them to the Trash"
        )
        self.assertEqual(status, 0, output)
        self.assert_installed_contract()

    def test_found_commands_folder_is_never_the_client_folder(self) -> None:
        # With an unreadable record, discovery finds a custom commands folder by
        # its link into the client folder, even with the client folder on PATH.
        self.bin = self.prefix / "mybin"
        self.environment["REMCTL_BIN_DIR"] = str(self.bin)
        self.run_script(INSTALL, "--shell-completions", "none")
        (self.client / ".remctl-install-manifest.json").write_text("{not json")
        located = {key: value for key, value in self.environment.items()
                   if key not in {"PREFIX", "REMCTL_BIN_DIR", "REMCTL_APP_DIR"}}
        located["PATH"] = f"{self.client}:{self.bin}:{self.environment['PATH']}"
        dry = self.run_script(INSTALL, "--dry-run", "--shell-completions", "none", environment=located)
        self.assertIn(f"commands in {self.bin} and the app", dry.stdout)
        self.assertFalse((self.prefix / "bin").exists())

    def test_install_and_uninstall_share_one_location_finder(self) -> None:
        def finder(path: Path) -> str:
            return path.read_text().split("find_existing_install() {", 1)[1].split("\n}\n", 1)[0]
        self.assertEqual(finder(INSTALL), finder(UNINSTALL))

    def test_unmanifested_host_requires_explicit_one_time_adoption(self) -> None:
        self.make_legacy_2x_install()
        (self.bin / ".remctl-install-manifest.json").unlink()

        refused = self.run_script(
            INSTALL, "--dry-run", "--shell-completions", "none", check=False
        )
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("--adopt-existing-install", refused.stdout)

        adopted = self.run_script(
            INSTALL,
            "--adopt-existing-install",
            "--shell-completions",
            "none",
        )
        self.assertEqual(adopted.returncode, 0)
        self.assert_installed_contract()

    def make_legacy_171_install(self) -> None:
        """Turn a fresh install into the exact file set RemCTL 1.7.1 left in bin."""
        scripts = ("remctl", "remctl_runtime.py", "remctl_images.py", "remctl_serialization.py", "remctl_smart_lists.py")
        try:
            sources = {name: subprocess.run(["git", "show", f"v1.7.1:{name}"], cwd=ROOT, check=True,
                                            capture_output=True).stdout for name in scripts}
        except (OSError, subprocess.CalledProcessError):
            self.skipTest("the v1.7.1 tag is not available")
        self.make_legacy_2x_install()
        shutil.rmtree(self.app)
        self.agent.unlink()
        kept = set(scripts) | {"remctl-bridge", "remctl-private", "remctl-permissions", "remctl-permissions-icon.png"}
        for path in sorted(self.bin.iterdir()):
            if path.name not in kept:
                shutil.rmtree(path) if path.is_dir() and not path.is_symlink() else path.unlink()
        for name, data in sources.items():
            (self.bin / name).write_bytes(data)
        (self.bin / "remctl").chmod(0o755)
        (self.bin / "completions").mkdir()
        for alias in ("remctl", "rctl", "reminders"):
            if alias != "remctl":
                (self.bin / alias).symlink_to("remctl")
            # 1.7.1 generated each alias separately; CLI_NAME changes its output.
            completion = subprocess.run([sys.executable, str(self.bin / alias), "completion", "zsh"],
                                        check=True, capture_output=True).stdout
            (self.bin / "completions" / f"_{alias}").write_bytes(completion)

    def run_in_terminal(self, *arguments: str, answer: str, prompt: bytes) -> tuple[int, str]:
        """Run the installer on a pseudo-terminal and answer its first prompt. "\x03" presses Ctrl-C."""
        import fcntl, pty, select, termios
        master, slave = pty.openpty()
        # Ctrl-C reaches only the processes this terminal controls.
        process = subprocess.Popen([str(INSTALL), *arguments], cwd=ROOT, env=installer_safety.check(self.environment),
                                   stdin=slave, stdout=slave, stderr=slave, close_fds=True, start_new_session=True,
                                   preexec_fn=lambda: fcntl.ioctl(0, termios.TIOCSCTTY, 0))
        os.close(slave)
        output, answered = b"", False
        while True:
            ready, _, _ = select.select([master], [], [], 120)
            if not ready:
                process.kill()
                break
            try:
                chunk = os.read(master, 4096)
            except OSError:
                break
            if not chunk:
                break
            output += chunk
            if not answered and prompt in output:
                os.write(master, answer.encode() + (b"" if answer == "\x03" else b"\n"))
                answered = True
        os.close(master)
        return process.wait(timeout=120), output.decode(errors="replace")

    def new_mac_home(self) -> Path:
        """An empty home folder and a new Mac's PATH, which has no ~/bin."""
        home = self.prefix / "home"
        home.mkdir()
        self.environment.update(HOME=str(home), PATH="/usr/bin:/bin:/usr/sbin:/sbin")
        self.environment.pop("ZDOTDIR", None)
        return home

    def test_guided_install_offers_to_add_the_commands_folder_to_path(self) -> None:
        home = self.new_mac_home()
        question, full = b"Add remctl to Terminal's PATH? [Y/n]", f"{self.bin}/remctl today"
        line = f'export PATH="$PATH:{self.bin}"'
        profiles = lambda: {path.name: path.read_text() for path in home.glob(".*profile")}
        guided = ("--bootstrap", "--shell-completions", "none")

        # Never edit a profile without a yes or --add-to-path.
        code, output = self.run_in_terminal(*guided, answer="n", prompt=question)
        self.assertEqual((code, profiles()), (0, {}), output)
        self.assertIn(question.decode(), output)
        self.assertTrue(output.replace("\r", "").endswith(f"then open a new Terminal window:\n  {line}\n"), output)
        self.assertIn(f"Try it: {full}", output)
        code, output = self.run_in_terminal(*guided, "--non-interactive", answer="y", prompt=question)
        self.assertEqual((code, profiles()), (0, {}), output)
        self.assertNotIn(question.decode(), output)

        # Return means yes. The question isn't asked again, and the line isn't added twice.
        code, output = self.run_in_terminal(*guided, answer="", prompt=question)
        self.assertEqual(code, 0, output)
        self.assertTrue(output.replace("\r", "").endswith("Open a new Terminal window, then try: remctl today\n"), output)
        added = profiles()
        self.assertEqual(list(added.values()), [f"# Added by the RemCTL installer\n{line}\n"])
        code, output = self.run_in_terminal(*guided, answer="", prompt=question)
        self.assertNotIn(question.decode(), output)
        self.run_script(INSTALL, "--shell-completions", "none", "--add-to-path")
        self.assertEqual(profiles(), added)

        # A new window finds remctl. macOS's own mail command still wins over MailCTL's.
        other = self.bin / "mail"
        other.write_text("#!/bin/sh\n")
        other.chmod(0o755)
        shell = "/bin/zsh" if ".zprofile" in added else "/bin/bash"
        found = subprocess.run([shell, "-l", "-c", "command -v remctl mail"], env={"HOME": str(home)},
                               capture_output=True, text=True)
        self.assertEqual(found.stdout.split(), [str(self.bin / "remctl"), "/usr/bin/mail"])

    def test_ctrl_c_at_the_path_question_means_no_and_setup_goes_on(self) -> None:
        # 2.10.5 stopped there without saying how to use RemCTL.
        home = self.new_mac_home()
        code, output = self.run_in_terminal("--bootstrap", "--shell-completions", "none", answer="\x03",
                                            prompt=b"Add remctl to Terminal's PATH? [Y/n]")
        self.assertEqual((code, list(home.glob(".*profile"))), (0, []), output)
        self.assertIn(f"Try it: {self.bin}/remctl today", output)
        self.assertIn(f'export PATH="$PATH:{self.bin}"', output.splitlines()[-1])

    def test_uninstall_keeps_the_path_line_while_another_tool_uses_the_folder(self) -> None:
        home = self.new_mac_home()
        self.run_script(INSTALL, "--shell-completions", "none", "--add-to-path")
        profile = next(home.glob(".*profile"))
        with_line = "export EDITOR=vi\n" + profile.read_text() + "alias ll='ls -l'\n"
        profile.write_text(with_line)
        other = self.bin / "mailctl"
        other.write_text("#!/bin/sh\n")
        kept = self.run_script(UNINSTALL)
        self.assertIn("other commands are in that folder", kept.stdout)
        self.assertFalse((self.bin / "remctl").exists())
        self.assertEqual(profile.read_text(), with_line)

        self.run_script(INSTALL, "--shell-completions", "none")
        other.unlink()
        self.run_script(UNINSTALL, "--dry-run")
        self.assertEqual(profile.read_text(), with_line)
        self.run_script(UNINSTALL)
        self.assertEqual(profile.read_text(), "export EDITOR=vi\nalias ll='ls -l'\n")

    def test_exact_171_install_upgrades_after_a_yes_in_terminal(self) -> None:
        self.make_legacy_171_install()
        before = sha256(self.bin / "remctl")

        # Older 2.x accepted aliases copied from _remctl; keep that upgrade path.
        aliases = {name: (self.bin / "completions" / name).read_bytes()
                   for name in ("_rctl", "_reminders")}
        for name in aliases:
            (self.bin / "completions" / name).write_bytes((self.bin / "completions/_remctl").read_bytes())
        copied = self.run_script(INSTALL, "--dry-run", "--shell-completions", "none")
        self.assertIn("it would be upgraded in place", copied.stdout)
        for name, data in aliases.items():
            (self.bin / "completions" / name).write_bytes(data)

        refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
        self.assertNotEqual(refused.returncode, 0)
        self.assertIn("RemCTL 1.7.1 is installed", refused.stdout)
        self.assertIn("Nothing was changed", refused.stdout)
        self.assertEqual(sha256(self.bin / "remctl"), before)

        status, output = self.run_in_terminal("--shell-completions", "none", answer="y", prompt=b"Upgrade it?")
        self.assertEqual(status, 0, output)
        self.assert_installed_contract()

    def test_unverifiable_old_install_is_left_alone_without_a_terminal(self) -> None:
        self.make_legacy_171_install()
        for name in ("remctl_images.py", "completions/_rctl"):
            with self.subTest(name=name):
                modified = self.bin / name
                original = modified.read_bytes()
                modified.write_text("# edited by hand\n")
                refused = self.run_script(INSTALL, "--shell-completions", "none", check=False)
                self.assertNotEqual(refused.returncode, 0)
                self.assertIn("can't verify its files", refused.stdout)
                self.assertIn("Nothing was changed", refused.stdout)
                self.assertEqual(modified.read_text(), "# edited by hand\n")
                modified.write_bytes(original)

    def test_upgrade_corrects_the_device_service_file_and_a_failed_one_restores_it(self) -> None:
        service = self.agents / "net.macstories.remctl.mcp-http.plist"
        old = {
            "Label": "net.macstories.remctl.mcp-http",
            "ProgramArguments": ["/custom/python3", "/custom/bin/remctl", "mcp", "serve", "--http"],
            "RunAtLoad": True, "KeepAlive": True, "ProcessType": "Background",
            "EnvironmentVariables": {"NO_COLOR": "1", "ADDED_BY_HAND": "yes"},
        }
        # Never set up: an install must not create it.
        self.run_script(INSTALL, "--shell-completions", "none")
        self.assertFalse(service.exists())
        # The host's own file, as RemCTL wrote it before 2.11.4.
        host = plistlib.loads(self.agent.read_bytes())
        self.assertEqual(host.pop("ProcessType"), "Interactive")
        self.agent.write_bytes(plistlib.dumps(host))

        original = plistlib.dumps(old, fmt=plistlib.FMT_BINARY)
        service.write_bytes(original)
        service.chmod(0o600)
        # The third pair is this file, so it had already been replaced.
        failed = self.run_script(INSTALL, "--shell-completions", "none", check=False,
                                 environment=dict(self.environment, REMCTL_TEST_PUBLISH_FAIL_AT="3"))
        self.assertIn("injected publish failure", failed.stdout)
        self.assertEqual(service.read_bytes(), original)
        self.assertEqual(plistlib.loads(self.agent.read_bytes()), host)
        self.assert_no_backups()

        self.run_script(INSTALL, "--shell-completions", "none")
        self.assertEqual(plistlib.loads(service.read_bytes()), {**old, "ProcessType": "Interactive"})
        self.assertEqual(service.stat().st_mode & 0o777, 0o600)
        self.assertEqual(plistlib.loads(self.agent.read_bytes()), {**host, "ProcessType": "Interactive"})
        self.assert_no_backups()

        # An interrupted install left this file's backup: neither script may go on.
        leftover = Path(f"{service}.remctl-transaction-backup")
        leftover.write_bytes(original)
        for script in (INSTALL, UNINSTALL):
            blocked = self.run_script(script, check=False)
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn(str(leftover), blocked.stdout)
        leftover.unlink()

        # Someone else's file under this name stays as it is.
        foreign = plistlib.dumps({**old, "ProgramArguments": ["/usr/bin/true"]})
        service.write_bytes(foreign)
        self.run_script(INSTALL, "--shell-completions", "none")
        self.assertEqual(service.read_bytes(), foreign)
        self.assertEqual(list(self.agents.glob("*.remctl-stage.*")), [])
        self.run_script(UNINSTALL, "--keep-config")
        self.assertFalse(self.agent.exists())

    def test_failed_rollback_preserves_recovery_evidence(self) -> None:
        self.run_script(INSTALL, "--shell-completions", "none")
        injected = self.environment.copy()
        injected["REMCTL_TEST_PUBLISH_FAIL_AT"] = "5"
        # -4 = the fourth published pair (remctl_runtime.py) counted from the oldest
        # journal entry, so the injected failure always hits a file that has a backup.
        injected["REMCTL_TEST_ROLLBACK_FAIL_AT"] = "-4"
        result = self.run_script(
            INSTALL,
            "--shell-completions",
            "none",
            environment=injected,
            check=False,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("RECOVERY ERROR", result.stdout)
        self.assertTrue(list(self.prefix.rglob("*.remctl-transaction-backup")))
        self.assertTrue(list((self.prefix / "tmp").glob("remctl-build.*/publish-journal")))

    def test_uninstall_refuses_live_socket_then_removes_same_stale_inode(self) -> None:
        self.bin.mkdir()
        marker = self.bin / ".remctl-capability-host-app"
        marker.write_text(str(self.app) + "\n")
        marker.chmod(0o600)
        write_manifest(self.bin, [".remctl-capability-host-app"])
        self.socket.parent.mkdir(parents=True, mode=0o700)
        self.socket.parent.chmod(0o700)
        listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            listener.bind(str(self.socket))
            self.socket.chmod(0o600)
            listener.listen(1)
            blocked = self.run_script(UNINSTALL, "--keep-config", check=False)
            self.assertNotEqual(blocked.returncode, 0)
            self.assertIn("still live or changed identity", blocked.stdout)
            self.assertTrue(self.socket.exists())
            self.assertTrue(marker.exists())
        finally:
            listener.close()

        removed = self.run_script(UNINSTALL, "--keep-config", check=False)
        self.assertEqual(removed.returncode, 0, removed.stdout)
        self.assertFalse(self.socket.exists())
        self.assertFalse(marker.exists())

    def test_installer_has_protected_import_and_identity_continuity_checks(self) -> None:
        source = INSTALL.read_text()
        self.assertIn("all(import_root_protected(entry) for entry in sys.path if entry)", source)
        self.assertIn("POLICY_PROTOCOL_VERSION", source)
        self.assertIn("ast.literal_eval", source)
        self.assertNotIn('"protocolVersion":1', source)
        self.assertIn("TeamIdentifier=", source)
        self.assertIn("designated => ", source)
        self.assertIn('codesign -d --extract-certificates="$CERTIFICATE_PREFIX"', source)
        self.assertIn("LEAF_CERTIFICATE_SHA1", source)
        self.assertIn("^[0-9A-F]{40}$", source)
        self.assertIn("rollback verification failed", source)

    def test_real_identity_name_dry_run_extracts_canonical_leaf_hash(self) -> None:
        identities = subprocess.run(
            ["security", "find-identity", "-v", "-p", "codesigning"],
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=10,
            check=False,
        ).stdout
        match = re.search(
            r'^\s*\d+\)\s+([0-9A-F]{40})\s+"(Apple Development:[^"]+)"',
            identities,
            re.MULTILINE,
        )
        if match is None:
            self.skipTest("No Apple Development signing identity is available")

        environment = self.environment.copy()
        environment.pop("REMCTL_SKIP_LAUNCHSERVICES", None)
        environment["REMCTL_CODESIGN_IDENTITY"] = match.group(2)
        # The certificate is in the real home folder's keychain. A dry run writes nothing there.
        environment["HOME"] = str(Path.home())
        protected_python = next(
            (
                path
                for path in (
                    Path("/Library/Frameworks/Python.framework/Versions/3.13/bin/python3"),
                    Path("/Library/Frameworks/Python.framework/Versions/3.14/bin/python3"),
                )
                if path.exists()
            ),
            None,
        )
        if protected_python is None:
            self.skipTest("No protected framework Python is available")
        environment["REMCTL_CAPABILITY_PYTHON"] = str(protected_python)
        result = self.run_script(
            INSTALL,
            "--dry-run",
            "--shell-completions",
            "none",
            environment=environment,
        )
        self.assertIn("Signing: REMCTL_CODESIGN_IDENTITY", result.stdout)
        self.assertIn(f"Signing certificate SHA-1: {match.group(1)}", result.stdout)
        self.assertIn("Dry run complete", result.stdout)
        self.assertFalse(self.app.exists())
        self.assertFalse(self.agent.exists())

    def test_uninstaller_never_resets_privacy_grants(self) -> None:
        self.assertNotIn("tccutil", UNINSTALL.read_text().lower())


if __name__ == "__main__":
    unittest.main()
