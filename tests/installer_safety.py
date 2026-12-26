"""Keeps installer tests away from the RemCTL this Mac really uses.

install.sh and uninstall.sh look for an installed RemCTL in the home folder and
on PATH, so a test needs its own home folder, a PATH without the real command,
and a last check before each run that everything it names is temporary.
"""

from __future__ import annotations

import os
from pathlib import Path


LOCATIONS = ("HOME", "PREFIX", "REMCTL_BIN_DIR", "REMCTL_APP_DIR", "REMCTL_LAUNCH_AGENT_DIR", "REMCTL_CONFIG_DIR",
             "XDG_CONFIG_HOME", "ZDOTDIR", "TMPDIR")


def isolated(home: Path, **values: str) -> dict[str, str]:
    """This process's environment with another home folder, no chosen locations, and no real remctl on PATH."""
    environment = {key: value for key, value in os.environ.items()
                   if key not in LOCATIONS and key not in ("CLAUDE_CONFIG_DIR", "CODEX_HOME")}
    environment["PATH"] = os.pathsep.join(folder for folder in os.environ.get("PATH", os.defpath).split(os.pathsep)
                                          if folder and not os.path.lexists(os.path.join(folder, "remctl")))
    environment.update(HOME=str(home), **values)
    return environment


def check(environment: dict[str, str]) -> dict[str, str]:
    """Refuse to run the installer if anything it could write to is outside /private/tmp."""
    for name in LOCATIONS:
        value = environment.get(name)
        if name == "HOME" and not value or value and not os.path.realpath(value).startswith("/private/tmp/"):
            raise AssertionError(f"an installer test would use {name}={value}")
    for folder in environment.get("PATH", "").split(os.pathsep):
        command = os.path.join(folder, "remctl")
        if os.path.lexists(command) and not os.path.realpath(folder).startswith("/private/tmp/"):
            raise AssertionError(f"an installer test would find the real {command}")
    return environment
