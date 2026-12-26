"""Shared runtime helpers for RemCTL scripts."""

from __future__ import annotations

import ipaddress
import os
import pwd
import re
import shlex
import shutil
import socket
import tempfile
from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path
from urllib.parse import urlparse

DEFAULT_STORE_SUBPATH = Path(
    "Library/Group Containers/group.com.apple.reminders/Container_v1/Stores"
)
TRUTHY = {"1", "true", "yes", "on"}

CAPABILITY_HOST_MODE_ENV = "REMCTL_CAPABILITY_HOST"
CAPABILITY_HOST_ACTIVE_ENV = "REMCTL_CAPABILITY_HOST_ACTIVE"
CAPABILITY_HOST_MODES = frozenset({"auto", "force", "direct"})
LOCAL_COMMANDS = frozenset(
    {
        "completion",
        "doctor",
        "list-symbols",
        "mcp",
        "onboard",
        "permissions",
        "setup",
    }
)
HOSTED_COMMANDS = frozenset(
    {
        "add",
        "delete",
        "deleted",
        "restore",
        "done",
        "edit",
        "export",
        "flag",
        "flagged",
        "group-create",
        "group-delete",
        "group-edit",
        "group-info",
        "groups",
        "import",
        "info",
        "link",
        "list-create",
        "list-delete",
        "list-edit",
        "list-info",
        "list-link",
        "list-pin",
        "list-rename",
        "list-unpin",
        "lists",
        "location-lookup",
        "open",
        "overdue",
        "reminder-move",
        "search",
        "section-create",
        "section-delete",
        "section-rename",
        "sections",
        "sharees",
        "show",
        "smart-list-create",
        "smart-list-delete",
        "smart-list-edit",
        "smart-lists",
        "stats",
        "subtasks",
        "tags",
        "template-apply",
        "template-create",
        "template-delete",
        "template-info",
        "templates",
        "today",
        "undone",
        "unflag",
        "upcoming",
        "urgent",
        "workspace",
    }
)


def env_bool(name: str, default: bool = False) -> bool:
    value = os.environ.get(name)
    if value is None:
        return default
    return value.strip().lower() in TRUTHY


def capability_host_mode(environ: dict[str, str] | None = None) -> str:
    """Return the requested execution mode after applying direct-only guards.

    The host's internal child process always uses direct execution. A custom
    Reminders store uses direct execution unless force mode requests the host,
    which is an explicit configuration conflict.
    """

    environment = os.environ if environ is None else environ
    if environment.get(CAPABILITY_HOST_ACTIVE_ENV) == "1":
        return "direct"
    raw_mode = environment.get(CAPABILITY_HOST_MODE_ENV, "auto").strip().lower()
    mode = raw_mode or "auto"
    if mode not in CAPABILITY_HOST_MODES:
        choices = ", ".join(sorted(CAPABILITY_HOST_MODES))
        raise ValueError(
            f"invalid {CAPABILITY_HOST_MODE_ENV} value {raw_mode!r}; expected {choices}"
        )
    if environment.get("REMCTL_STORE_DIR"):
        if mode == "force":
            raise ValueError(
                "REMCTL_CAPABILITY_HOST=force conflicts with REMCTL_STORE_DIR; "
                "custom stores can run only in auto or direct mode"
            )
        return "direct"
    return mode


def capability_host_command_scope(command: str | None) -> str:
    """Classify one parsed command as local-only or permission-bearing."""

    if command is None or command in HOSTED_COMMANDS:
        return "hosted"
    if command in LOCAL_COMMANDS:
        return "local"
    raise ValueError(f"unclassified RemCTL command: {command!r}")


def resolve_store_dir() -> Path:
    override = os.environ.get("REMCTL_STORE_DIR")
    if override:
        return Path(override).expanduser()
    return Path.home() / DEFAULT_STORE_SUBPATH


def resolve_config_dir(app_name: str = "remctl") -> Path:
    override = os.environ.get("REMCTL_CONFIG_DIR")
    if override:
        return Path(override).expanduser()
    xdg = os.environ.get("XDG_CONFIG_HOME")
    base = Path(xdg).expanduser() if xdg else (Path.home() / ".config")
    return base / app_name


def ensure_private_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)
    try:
        path.chmod(0o700)
    except OSError:
        pass


def write_private_text_file(path: Path, text: str) -> None:
    """Publish complete private state without exposing a truncated token/config."""
    ensure_private_dir(path.parent)
    if path.is_symlink():
        raise OSError(f"Refusing to overwrite a symbolic link: {path}")
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def resolve_binary_path(script_path: str, binary_name: str, env_var: str) -> Path:
    override = os.environ.get(env_var)
    if override:
        return Path(override).expanduser()

    script_dir = Path(script_path).resolve().parent
    candidates = [
        script_dir / binary_name,
        script_dir / "bin" / binary_name,
        Path.home() / "bin" / binary_name,
        Path.home() / ".local" / "bin" / binary_name,
    ]
    for candidate in candidates:
        if candidate.exists():
            return candidate

    discovered = shutil.which(binary_name)
    if discovered:
        return Path(discovered)

    return script_dir / binary_name


# uninstall.sh looks for this comment and removes it with the line under it.
PATH_MARKER = "# Added by the RemCTL installer"


@dataclass(frozen=True)
class TerminalPath:
    """Whether Terminal finds the folder remctl is in, and how to make it."""

    folder: Path
    on_path: bool  # this process's PATH finds remctl
    profile: Path | None  # the file the login shell reads; None for a shell we don't know
    line: str | None  # what to add to that file; None if the folder can't be added
    in_profile: bool  # the file already lets a new window find remctl

    @property
    def profile_name(self) -> str:
        """The profile as a person writes it, such as ~/.zprofile."""
        home = Path.home()
        return f"~/{self.profile.relative_to(home)}" if self.profile.is_relative_to(home) else str(self.profile)

    @property
    def command(self) -> str:
        """What to type in this window: `remctl`, or its full path if that isn't found."""
        full = self.folder / "remctl"
        found = shutil.which("remctl")
        if found and os.path.realpath(found) == os.path.realpath(full):
            return "remctl"
        return shlex.quote(str(full))

    def advice(self) -> list[str]:
        """The last lines of setup. The command in them works when typed."""
        if self.in_profile and not self.on_path:
            return ["Open a new Terminal window, then try: remctl today"]
        lines = [f"Try it: {self.command} today"]
        if self.line and not self.on_path:
            lines += [f"To type just remctl, add this line to {self.profile_name}, then open a new Terminal window:",
                      f"  {self.line}"]
        return lines


def terminal_path(folder: Path | str) -> TerminalPath:
    """Look for the commands folder on PATH, then in the login shell's profile.

    An upgrade to 2.12.0 leaves links in ~/bin, the old commands folder. `remctl`
    works through them, so ~/bin counts too while its link leads to the same file.
    """
    folder = Path(folder)
    home = Path.home()
    folders = [folder]
    linked = home / "bin" / "remctl"
    # Not Path.exists(): on Python 3.13 it raises for a folder this user can't open.
    if linked.parent != folder and os.path.exists(linked) and os.path.realpath(linked) == os.path.realpath(folder / "remctl"):
        folders.append(linked.parent)
    real = {os.path.realpath(each) for each in folders}
    on_path = any(entry and os.path.realpath(entry) in real for entry in os.environ.get("PATH", "").split(os.pathsep))
    try:
        shell = Path(pwd.getpwuid(os.getuid()).pw_shell).name
    except KeyError:
        shell = ""
    if shell == "zsh":
        profile = Path(os.environ.get("ZDOTDIR") or home) / ".zprofile"
    elif shell == "bash":
        # bash reads only the first of these, so a new .bash_profile would turn off the others.
        names = (".bash_profile", ".bash_login", ".profile")
        profile = next((home / name for name in names if os.path.exists(home / name)), home / names[0])
    elif shell == "fish":
        profile = Path(os.environ.get("XDG_CONFIG_HOME") or home / ".config") / "fish" / "conf.d" / "remctl.fish"
    elif shell in ("sh", "dash", "ksh"):
        profile = home / ".profile"
    else:
        profile = None

    def as_entry(each: Path) -> str:
        return "$HOME" + str(each)[len(str(home)):] if each.is_relative_to(home) else str(each)

    entry = as_entry(folder)
    rest = entry.removeprefix("$HOME")
    line = None
    if profile and not re.search(r'["`$:\\\n]', rest):
        # Always last, so nothing in the folder can replace a macOS command: MailCTL
        # installs ~/bin/mail. `fish_add_path --global` would put the folder first.
        line = f'fish_add_path --path --append "{entry}"' if shell == "fish" else f'export PATH="$PATH:{entry}"'
    try:
        lines = profile.read_text(encoding="utf-8", errors="replace").splitlines() if line else []
    except OSError:
        lines = []
    in_profile = False
    if lines:
        spellings = "|".join(re.escape(name) for each in folders for name in
                             (as_entry(each), as_entry(each).replace("$HOME", "${HOME}"), str(each)))
        adds_folder = re.compile(
            rf"(?<![A-Za-z_])(?:PATH\+?=|path\+?=|fish_add_path\s).*?(?<![\w/])(?:{spellings})/?(?=[\s:\"')]|$)")
        for text_line in lines:
            code = re.split(r"(?:^|\s)#", text_line, maxsplit=1)[0]
            # The shell expands ~/bin, but not "~/bin".
            code = re.sub(r"""("[^"]*"|'[^']*')|~/""", lambda match: match[1] or "$HOME/", code)
            in_profile = in_profile or bool(adds_folder.search(code))
    return TerminalPath(folder, on_path, profile, line, in_profile)


def add_to_terminal_path(path: TerminalPath) -> None:
    """Append RemCTL's comment and PATH line to the login shell's profile."""
    path.profile.parent.mkdir(parents=True, exist_ok=True)
    with open(path.profile, "a+b") as profile:
        if profile.tell():
            profile.seek(-1, os.SEEK_END)
            if profile.read(1) != b"\n":
                profile.write(b"\n")
        profile.write(f"{PATH_MARKER}\n{path.line}\n".encode())


def start_of_day(now: datetime | None = None) -> datetime:
    current = now or datetime.now()
    return current.replace(hour=0, minute=0, second=0, microsecond=0)


def due_today_window(now: datetime | None = None) -> tuple[datetime, datetime]:
    sod = start_of_day(now)
    return sod, sod + timedelta(days=1)


def upcoming_window(days: int = 7, now: datetime | None = None) -> tuple[datetime, datetime]:
    sod = start_of_day(now)
    return sod, sod + timedelta(days=days + 1)


def mask_secret(secret: str, visible_chars: int = 4) -> str:
    if len(secret) <= visible_chars * 2:
        return "*" * len(secret)
    return f"{secret[:visible_chars]}...{secret[-visible_chars:]}"


# Rich links can open an app (obsidian://, things:) as well as a website. These
# schemes read local files, run script, or reach file servers, so they stay out.
# remctl-private.m keeps the same list in blockedLinkSchemes().
BLOCKED_LINK_SCHEMES = frozenset({
    "about", "afp", "blob", "data", "file", "ftp", "ftps", "javascript", "nfs",
    "sftp", "smb", "ssh", "telnet", "vbscript", "vnc", "ws", "wss",
})
_URL_SCHEME = re.compile(r"[A-Za-z][A-Za-z0-9+.-]*")


def rich_link_url_problem(url: str) -> str | None:
    """Say why a URL can't become a rich link, or return None when it can.

    Web links must reach a public host. Any other scheme is an app link, which
    Reminders opens in that app, unless it is in BLOCKED_LINK_SCHEMES.
    """
    scheme, colon, rest = (url or "").partition(":")
    if not colon or not rest or not _URL_SCHEME.fullmatch(scheme) or any(ch.isspace() or ord(ch) < 32 for ch in url):
        return "needs a web URL (https://...) or an app link such as obsidian://open?vault=Notes."
    scheme = scheme.lower()
    if scheme in {"http", "https"}:
        if not is_safe_remote_url(url):
            return "must resolve to a public http or https host."
        return None
    if scheme in BLOCKED_LINK_SCHEMES:
        return f"can't use {scheme}: links. Use a web URL or an app link such as obsidian://."
    return None


def is_safe_remote_url(url: str) -> bool:
    try:
        parsed = urlparse(url)
    except ValueError:
        return False

    if parsed.scheme not in {"http", "https"}:
        return False
    if parsed.username or parsed.password:
        return False

    try:
        hostname = parsed.hostname
        port = parsed.port or (443 if parsed.scheme == "https" else 80)
    except ValueError:
        return False
    if not hostname or hostname.rstrip(".").endswith((".local", ".localhost")) or hostname.rstrip(".") == "localhost":
        return False
    # TUN proxies use this range for DNS placeholders. Never allow it as an
    # explicit IP target, including legacy IPv4 spellings such as 0xc6120001.
    literal = False
    literal_host = hostname.rstrip(".")
    try:
        ipaddress.ip_address(literal_host)
        literal = True
    except ValueError:
        try:
            socket.inet_aton(literal_host)
            literal = True
        except OSError:
            pass
    try:
        addrinfo = socket.getaddrinfo(
            hostname,
            port,
            type=socket.SOCK_STREAM,
        )
    except socket.gaierror:
        return False

    if not addrinfo:
        return False
    for _, _, _, _, sockaddr in addrinfo:
        ip = ipaddress.ip_address(sockaddr[0])
        if not literal and ip.version == 4 and ip in ipaddress.ip_network("198.18.0.0/15"):
            continue
        if (
            ip.is_private
            or ip.is_loopback
            or ip.is_link_local
            or ip.is_multicast
            or ip.is_reserved
            or ip.is_unspecified
        ):
            return False
    return True


def is_safe_terminal_text(text: str) -> bool:
    return not any(
        ord(char) < 0x20 or 0x7F <= ord(char) <= 0x9F
        for char in str(text)
    )
