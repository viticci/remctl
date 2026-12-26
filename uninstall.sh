#!/bin/bash
# Removes only artifacts whose identity matches the RemCTL installer contract.

set -euo pipefail

DRY_RUN=0
KEEP_CONFIG=0
usage() {
    cat <<'EOF'
Usage: ./uninstall.sh [options]

Options:
  --dry-run       Print what would be stopped and removed
  --keep-config   Keep the RemCTL config directory
  -h, --help      Show this help text

PREFIX, REMCTL_BIN_DIR, REMCTL_APP_DIR, and REMCTL_LAUNCH_AGENT_DIR select
the same destinations as install.sh. Without them, the uninstaller finds the
installed RemCTL from its LaunchAgent. The links an upgrade left in ~/bin go too.
A PATH line that install.sh added to your
shell's profile is removed too, unless the commands folder holds other commands.
Full Disk Access, Reminders, and Automation
grants for the signed RemCTL Capability Host are left unchanged.
EOF
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        --dry-run) DRY_RUN=1; shift ;;
        --keep-config) KEEP_CONFIG=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

RED='\033[38;2;224;47;55m'; GREEN='\033[38;2;97;187;70m'; YELLOW='\033[38;2;253;181;21m'
BLUE='\033[38;2;0;157;220m'; DIM='\033[2m'; BOLD='\033[1m'; RESET='\033[0m'
fail() { echo -e "${RED}ERROR:${RESET} $*" >&2; exit 1; }

LAUNCH_AGENT_DIR="${REMCTL_LAUNCH_AGENT_DIR:-$HOME/Library/LaunchAgents}"
AGENT_LABEL="net.macstories.remctl.capability-host"
# An upgrade or uninstall that names no location reuses the installed RemCTL's,
# so the disk image's Install RemCTL doesn't add a second copy beside a custom
# one. The host's LaunchAgent records the app and the PREFIX-based socket; the
# client folder's manifest records the commands folder. Every path found here
# still goes through the ownership checks. install.sh and uninstall.sh carry
# the same function; a test keeps them identical.
# Prints PREFIX, the app folder, and the commands folder (empty when not found).
find_existing_install() {
    local agent="$LAUNCH_AGENT_DIR/$AGENT_LABEL.plist" host socket prefix app_dir client bin_dir="" candidate manifest marker
    local host_suffix="/RemCTL Capability Host.app/Contents/MacOS/RemCTL Capability Host"
    local socket_suffix="/Library/Application Support/RemCTL/capability-host.sock"
    local -a candidates path_entries
    [[ -f "$agent" && ! -L "$agent" ]] || return 1
    host="$(/usr/bin/plutil -extract ProgramArguments.0 raw -o - "$agent" 2>/dev/null)" || return 1
    socket="$(/usr/bin/plutil -extract ProgramArguments.3 raw -o - "$agent" 2>/dev/null)" || return 1
    [[ "$host" == /*"$host_suffix" && "$socket" == /*"$socket_suffix" ]] || return 1
    [[ "$host$socket" != *$'\n'* ]] || return 1
    app_dir="${host%"$host_suffix"}"; prefix="${socket%"$socket_suffix"}"
    [[ -n "$app_dir" && -n "$prefix" ]] || return 1
    client="$prefix/Library/Application Support/RemCTL/Client"
    manifest="$client/.remctl-install-manifest.json"
    if [[ -f "$manifest" && ! -L "$manifest" ]]; then
        bin_dir="$(/usr/bin/plutil -extract binDir raw -o - "$manifest" 2>/dev/null || true)"
        [[ "$bin_dir" == /* && "$bin_dir" != *$'\n'* ]] || bin_dir=""
    fi
    if [[ -z "$bin_dir" ]]; then
        # No readable record: look where the commands could be, in the PREFIX's
        # bin, ~/.local/bin for the home PREFIX, then each PATH folder. A folder
        # counts if it holds this install's link into the client folder (2.7.3
        # and later) or, before 2.7.3, this user's one-line marker naming the app.
        candidates=("$prefix/bin")
        if [[ "$prefix" == "$HOME" ]]; then candidates+=("$HOME/.local/bin"); fi
        IFS=: read -r -a path_entries <<< "${PATH:-}"
        candidates+=(${path_entries[@]+"${path_entries[@]}"})
        for candidate in "${candidates[@]}"; do
            [[ "$candidate" == /* && -d "$candidate" ]] || continue
            while [[ "$candidate" == */ && "$candidate" != "/" ]]; do candidate="${candidate%/}"; done
            if [[ -d "$client" && "$candidate" -ef "$client" ]]; then continue; fi
            if [[ -L "$candidate/remctl" && "$(readlink "$candidate/remctl")" == "$client/remctl" ]]; then
                bin_dir="$candidate"; break
            fi
            marker="$candidate/.remctl-capability-host-app"
            if [[ -f "$marker" && ! -L "$marker" && -O "$marker" && "$(wc -l < "$marker" | tr -d ' ')" == "1" &&
                  "$(sed -n '1p' "$marker")" == "$app_dir/RemCTL Capability Host.app" ]]; then
                bin_dir="$candidate"; break
            fi
        done
    fi
    printf '%s\n%s\n%s\n' "$prefix" "$app_dir" "$bin_dir"
}
PREFIX_WAS_SET=0
if [[ -n "${PREFIX+x}" ]]; then PREFIX_WAS_SET=1; fi
FOUND_BIN_DIR=""
EXISTING_INSTALL=""
if [[ "$PREFIX_WAS_SET" == "0" && -z "${REMCTL_BIN_DIR:-}" && -z "${REMCTL_APP_DIR:-}" ]] && EXISTING_INSTALL="$(find_existing_install)"; then
    PREFIX="$(sed -n '1p' <<< "$EXISTING_INSTALL")"
    REMCTL_APP_DIR="$(sed -n '2p' <<< "$EXISTING_INSTALL")"
    FOUND_BIN_DIR="$(sed -n '3p' <<< "$EXISTING_INSTALL")"
fi
PREFIX="${PREFIX:-$HOME}"
APP_DIR="${REMCTL_APP_DIR:-$PREFIX/Applications}"
APP_PATH="$APP_DIR/RemCTL Capability Host.app"
HOST_EXECUTABLE="$APP_PATH/Contents/MacOS/RemCTL Capability Host"
AGENT_PATH="$LAUNCH_AGENT_DIR/$AGENT_LABEL.plist"
SOCKET_PATH="$PREFIX/Library/Application Support/RemCTL/capability-host.sock"
SUPPORT_DIR="$(dirname "$SOCKET_PATH")"
# Since 2.7.3 RemCTL's files live here, and the commands folder holds three links.
CLIENT_DIR="$SUPPORT_DIR/Client"
CLIENT_MANIFEST="$CLIENT_DIR/.remctl-install-manifest.json"
CONFIG_BASE="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_DIR="${REMCTL_CONFIG_DIR:-$CONFIG_BASE/remctl}"
SKIP_LAUNCHSERVICES="${REMCTL_SKIP_LAUNCHSERVICES:-0}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

if [[ -n "${REMCTL_BIN_DIR:-}" ]]; then
    BIN_DIRS=("$REMCTL_BIN_DIR")
elif [[ "$PREFIX_WAS_SET" == "1" ]]; then
    BIN_DIRS=("$PREFIX/bin")
elif [[ -n "$FOUND_BIN_DIR" ]]; then
    BIN_DIRS=("$FOUND_BIN_DIR")
elif [[ "$PREFIX" != "$HOME" ]]; then
    # Found from the LaunchAgent: a custom PREFIX, as if it had been given.
    BIN_DIRS=("$PREFIX/bin")
else
    BIN_DIRS=("$HOME/bin" "$HOME/.local/bin")
fi
# Where the client manifest says the commands are, when it can be read.
RECORDED_BIN_DIR=""
if [[ -f "$CLIENT_MANIFEST" && ! -L "$CLIENT_MANIFEST" ]]; then
    RECORDED_BIN_DIR="$(/usr/bin/plutil -extract binDir raw -o - "$CLIENT_MANIFEST" 2>/dev/null || true)"
fi
[[ "$RECORDED_BIN_DIR" == /* && "$RECORDED_BIN_DIR" != *$'\n'* ]] || RECORDED_BIN_DIR=""

# HOME may be a test's own folder; the account's real home never qualifies.
if [[ "$SKIP_LAUNCHSERVICES" == "1" && "$PREFIX" -ef "$(eval "echo ~$(id -un)")" ]]; then
    fail "REMCTL_SKIP_LAUNCHSERVICES is allowed only with a non-home PREFIX."
fi
if [[ "$SKIP_LAUNCHSERVICES" == "1" ]]; then
    if ! /usr/bin/python3 -I -S - "$PREFIX" "$LAUNCH_AGENT_DIR" <<'PYTHON'
import os, pwd, sys
prefix, agent = [os.path.realpath(path) for path in sys.argv[1:]]
home = os.path.realpath(pwd.getpwuid(os.getuid()).pw_dir)
login_directory = os.path.realpath(os.path.join(home, "Library/LaunchAgents"))
valid = prefix != home and agent != prefix and agent != login_directory and os.path.commonpath([prefix, agent]) == prefix
raise SystemExit(0 if valid else 1)
PYTHON
    then
        fail "Temp-prefix simulation requires a LaunchAgent directory under PREFIX after resolving symlinks; set REMCTL_LAUNCH_AGENT_DIR."
    fi
    # A simulation may only reuse a found install inside its own temp PREFIX.
    if [[ -n "${EXISTING_INSTALL:-}" ]]; then
        for path in "${BIN_DIRS[@]}" ${RECORDED_BIN_DIR:+"$RECORDED_BIN_DIR"} "$APP_DIR"; do
            [[ "$path" == "$PREFIX"/* ]] || fail "Temp-prefix simulation keeps every found destination under PREFIX."
        done
    fi
fi

safe_config_dir() {
    [[ -n "$CONFIG_DIR" && "$CONFIG_DIR" == /* && "$CONFIG_DIR" != "/" && "$CONFIG_DIR" != "$HOME" && "$CONFIG_DIR" != "$CONFIG_BASE" ]]
    [[ "$(basename "$CONFIG_DIR")" == "remctl" ]]
}
if [[ "$KEEP_CONFIG" != "1" ]]; then
    safe_config_dir || fail "Refusing suspicious config path before uninstall: $CONFIG_DIR"
fi

# A packaged installation supplies its own interpreter; uninstall must work on
# Macs without Xcode's /usr/bin/python3 shim or another Python installation.
UNINSTALL_PYTHON=/usr/bin/python3
if [[ -f "$APP_PATH/Contents/Resources/distribution.json" ]]; then
    /usr/bin/codesign --verify --deep --strict "$APP_PATH" || fail "Cannot use an invalid packaged runtime."
    packaged_python="$(cat "$APP_PATH/Contents/Resources/remctl-capability-python-path")"
    [[ "$packaged_python" == /Library/RemCTL/Python/*/bin/python3.13 ]] || fail "Invalid packaged Python path."
    if [[ "$SKIP_LAUNCHSERVICES" == "1" ]]; then
        packaged_python="$APP_PATH/Contents/Resources/Python/bin/python3.13"
    fi
    # The protected runtime under /Library can go missing (a migrated Mac, a
    # cleaned /Library). The signed app carries the same interpreter.
    if [[ ! -x "$packaged_python" ]]; then
        packaged_python="$APP_PATH/Contents/Resources/Python/bin/python3.13"
        echo -e "${DIM}The protected Python runtime is missing; using the copy inside the app.${RESET}" >&2
    fi
    [[ -x "$packaged_python" ]] || fail "The packaged Python runtime is missing, and the app has no copy. Install RemCTL again from the download, then uninstall."
    UNINSTALL_PYTHON="$packaged_python"
fi

plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null || true
}

agent_owned() {
    [[ -f "$AGENT_PATH" && ! -L "$AGENT_PATH" ]] || return 1
    "$UNINSTALL_PYTHON" -B -I -S - "$AGENT_PATH" "$AGENT_LABEL" "$HOST_EXECUTABLE" "$SOCKET_PATH" <<'PYTHON'
import plistlib, sys
path, label, host, socket = sys.argv[1:]
try:
    with open(path, "rb") as handle: value = plistlib.load(handle)
except (OSError, ValueError, plistlib.InvalidFileException): raise SystemExit(1)
# Before 2.11.4 the file had no ProcessType.
valid = isinstance(value, dict) and value.pop("ProcessType", "Interactive") == "Interactive" and value == {
    "Label": label,
    "ProgramArguments": [host,"--run-capability-host","--socket",socket],
    "RunAtLoad": True, "KeepAlive": True, "LimitLoadToSessionType": "Aqua",
    "Umask": 0o77, "StandardOutPath": "/dev/null", "StandardErrorPath": "/dev/null",
}
valid = valid and type(value["RunAtLoad"]) is bool and type(value["KeepAlive"]) is bool and type(value["Umask"]) is int
raise SystemExit(0 if valid else 1)
PYTHON
}

app_owned() {
    [[ -d "$APP_PATH" && ! -L "$APP_PATH" ]] || return 1
    local info="$APP_PATH/Contents/Info.plist"
    [[ -f "$info" && ! -L "$info" ]] || return 1
    [[ "$(plist_value "$info" CFBundleIdentifier)" == "$AGENT_LABEL" ]] || return 1
    [[ "$(plist_value "$info" CFBundleExecutable)" == "RemCTL Capability Host" ]] || return 1
    [[ -f "$HOST_EXECUTABLE" && ! -L "$HOST_EXECUTABLE" && -x "$HOST_EXECUTABLE" ]] || return 1
    /usr/bin/codesign --verify --deep --strict "$APP_PATH" >/dev/null 2>&1 || return 1
    local resources="$APP_PATH/Contents/Resources"
    local runtime="$resources/CapabilityRuntime"
    if [[ "$(cat "$resources/remctl-capability-host-socket-path" 2>/dev/null || true)" == "portable-user" ]]; then
        for required in "$resources/distribution.json" "$resources/python-manifest.json" "$runtime/bin/remctl-bridge" "$runtime/bin/remctl-private"; do
            [[ -f "$required" && ! -L "$required" ]] || return 1
        done
        return 0
    fi
    for required in \
        "$resources/remctl-capability-python-path" \
        "$resources/remctl-capability-host-socket-path" \
        "$resources/remctl-capability-host-launch-agent-path" \
        "$resources/remctl-capability-runtime.json" \
        "$runtime/bin/remctl-bridge" \
        "$runtime/bin/remctl-private"
    do
        [[ -f "$required" && ! -L "$required" ]] || return 1
    done
    [[ -x "$runtime/bin/remctl-bridge" && -x "$runtime/bin/remctl-private" ]] || return 1
    [[ "$(sed -n '1p' "$resources/remctl-capability-host-socket-path")" == "$SOCKET_PATH" ]] || return 1
    [[ "$(sed -n '1p' "$resources/remctl-capability-host-launch-agent-path")" == "$AGENT_PATH" ]] || return 1
}

bin_owned() {
    local bin_dir="$1"
    "$UNINSTALL_PYTHON" -B -I -S - "$bin_dir" <<'PY'
import hashlib,json,os,stat,sys
root=sys.argv[1]; manifest=os.path.join(root,".remctl-install-manifest.json")
managed={"remctl","remctl_runtime.py","remctl_images.py","remctl_serialization.py","remctl_smart_lists.py","remctl_broker.py","remctl_capability_policy.py","remctl_capabilities.py","remctl_mcp.py","remctl_events.py","remctl_workspace.py","remctl_plugin.py","remctl_workspace.html","remctl-list-symbols.json","remctl-list-artwork","remctl_mcp_widget.html","remctl-mcp-icon.png","remctl-mcp-icon-512.png","remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png",".remctl-capability-host-app",".remctl-capability-host-signing-identity","completions/_remctl","completions/_rctl","completions/_reminders","rctl","reminders"}
def present(): return {n for n in managed if os.path.lexists(os.path.join(root,n))}
def match(name,item):
 p=os.path.join(root,name)
 try: m=os.lstat(p)
 except OSError:return False
 if item.get("type")=="symlink": return stat.S_ISLNK(m.st_mode) and os.readlink(p)==item.get("target")
 if item.get("type")!="file" or not stat.S_ISREG(m.st_mode) or stat.S_ISLNK(m.st_mode):return False
 with open(p,"rb") as h:d=hashlib.sha256(h.read()).hexdigest()
 return d==item.get("sha256")
if os.path.lexists(manifest):
 try:
  m=os.lstat(manifest)
  if (not stat.S_ISREG(m.st_mode) or stat.S_ISLNK(m.st_mode) or m.st_uid!=os.getuid() or stat.S_IMODE(m.st_mode)!=0o600):raise ValueError
  value=json.load(open(manifest,encoding="utf-8")); entries=value["entries"]
  if not isinstance(entries,dict):raise ValueError
  valid=value.get("version")==1 and all(isinstance(item,dict) for item in entries.values())
  # A listed file that is already gone is fine; a changed or unlisted one is not.
  changed=sorted(n for n in present() if n not in entries or not match(n,entries[n]))
  valid=valid and not(set(entries)-managed) and not changed
  if changed:print("Changed since RemCTL installed them: "+", ".join(changed),file=sys.stderr)
 except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError):valid=False
 raise SystemExit(0 if valid else 1)
p=present()
legacy={"remctl":"82f71a03c10922e7f68601bc6d9e8300d394495330abe2e933d137b5405090dd","remctl_runtime.py":"051cdf8c72134f185f922de6489c3590d7efadfdfcc0158151c8b0508c2eee40","remctl_images.py":"c25523c5e8dca106bd122103b497b653527fa6a2a8e2bc49c57a5549f5782359","remctl_serialization.py":"4a23f4e8b1f5996de9a25788bce41baaf07e0efbb390a05d9ac6be04c8f6d6d9","remctl_smart_lists.py":"81a500c42712e1519c5af15244ec9b55483617aef3ca6a931c800d70fc2e29ee","completions/_remctl":"09539986de7736caeac55741d13281426c79639c8df02b552fc48207aa585c37","completions/_rctl":"09539986de7736caeac55741d13281426c79639c8df02b552fc48207aa585c37","completions/_reminders":"09539986de7736caeac55741d13281426c79639c8df02b552fc48207aa585c37"}
allowed=set(legacy)|{"remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png","rctl","reminders"}
valid=bool(p) and p<=allowed and set(legacy)<=p
for n,d in legacy.items():valid &= match(n,{"type":"file","sha256":d})
for n in ("rctl","reminders"):valid &= match(n,{"type":"symlink","target":"remctl"})
for n in p&{"remctl-bridge","remctl-private","remctl-permissions"}:
 m=os.lstat(os.path.join(root,n)); valid &= stat.S_ISREG(m.st_mode) and not stat.S_ISLNK(m.st_mode) and os.access(os.path.join(root,n),os.X_OK)
 with open(os.path.join(root,n),"rb") as h:valid &= h.read(4) in (b"\xcf\xfa\xed\xfe",b"\xfe\xed\xfa\xcf")
if p&{"remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png"}:valid=False
raise SystemExit(0 if valid else 1)
PY
}

# The 2.7.3 layout: a version 2 manifest in the client folder lists its files
# and the three links in the commands folder.
client_owned() {
    [[ -e "$CLIENT_MANIFEST" || -L "$CLIENT_MANIFEST" ]] || return 1
    "$UNINSTALL_PYTHON" -B -I -S - "$CLIENT_DIR" "$CLIENT_MANIFEST" <<'PY'
import hashlib,json,os,stat,sys
root,manifest=sys.argv[1:]
managed={"remctl","remctl_runtime.py","remctl_images.py","remctl_serialization.py","remctl_smart_lists.py","remctl_broker.py","remctl_capability_policy.py","remctl_capabilities.py","remctl_mcp.py","remctl_events.py","remctl_workspace.py","remctl_plugin.py","remctl_workspace.html","remctl-list-symbols.json","remctl-list-artwork","remctl_mcp_widget.html","remctl-mcp-icon.png","remctl-mcp-icon-512.png","remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png",".remctl-capability-host-app",".remctl-capability-host-signing-identity","completions/_remctl","completions/_rctl","completions/_reminders"}
def match(name,item):
 p=os.path.join(root,name)
 try: m=os.lstat(p)
 except OSError:return False
 if item.get("type")!="file" or not stat.S_ISREG(m.st_mode) or stat.S_ISLNK(m.st_mode):return False
 with open(p,"rb") as h:d=hashlib.sha256(h.read()).hexdigest()
 return d==item.get("sha256")
try:
 m=os.lstat(manifest)
 if (not stat.S_ISREG(m.st_mode) or stat.S_ISLNK(m.st_mode) or m.st_uid!=os.getuid() or stat.S_IMODE(m.st_mode)!=0o600):raise ValueError
 value=json.load(open(manifest,encoding="utf-8")); entries=value["entries"]
 valid=value.get("version")==2 and isinstance(entries,dict) and all(isinstance(item,dict) for item in entries.values())
 valid=valid and not(set(entries)-managed)
 # A listed file that is already gone is fine; a changed or unlisted one is not.
 changed=sorted(n for n in managed if os.path.lexists(os.path.join(root,n)) and (n not in entries or not match(n,entries[n])))
 if changed:print("Changed since RemCTL installed them: "+", ".join(os.path.join(root,n) for n in changed),file=sys.stderr)
 valid=valid and not changed
except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError):valid=False
raise SystemExit(0 if valid else 1)
PY
}

job_loaded() {
    launchctl print "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1
}

stop_job() {
    if job_loaded; then launchctl bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true; fi
    for _ in {1..50}; do job_loaded || return 0; sleep 0.1; done
    return 1
}

socket_owned() {
    "$UNINSTALL_PYTHON" -B -I -S - "$SOCKET_PATH" <<'PY'
import os, stat, sys
path=sys.argv[1]; parent=os.path.dirname(path)
metadata=os.lstat(path); parent_metadata=os.lstat(parent)
valid=(os.path.realpath(parent) == parent and stat.S_ISDIR(parent_metadata.st_mode)
    and parent_metadata.st_uid == os.getuid() and stat.S_IMODE(parent_metadata.st_mode) == 0o700
    and stat.S_ISSOCK(metadata.st_mode) and metadata.st_uid == os.getuid()
    and stat.S_IMODE(metadata.st_mode) == 0o600)
raise SystemExit(0 if valid else 1)
PY
}

safe_remove_socket() {
    "$UNINSTALL_PYTHON" -B -I -S - "$SOCKET_PATH" <<'PY'
import errno, os, socket, stat, sys
path=sys.argv[1]; parent=os.path.dirname(path); name=os.path.basename(path)
directory=os.open(parent,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
try:
    parent_metadata=os.fstat(directory)
    first=os.stat(name,dir_fd=directory,follow_symlinks=False)
    valid=(os.path.realpath(parent) == parent and stat.S_ISDIR(parent_metadata.st_mode)
        and parent_metadata.st_uid == os.getuid() and stat.S_IMODE(parent_metadata.st_mode) == 0o700
        and stat.S_ISSOCK(first.st_mode) and first.st_uid == os.getuid()
        and stat.S_IMODE(first.st_mode) == 0o600)
    if not valid: raise SystemExit(1)
    probe=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM)
    try:
        probe.settimeout(0.25); result=probe.connect_ex(path)
    finally: probe.close()
    if result == 0 or result not in (errno.ECONNREFUSED,errno.ENOENT): raise SystemExit(1)
    second=os.stat(name,dir_fd=directory,follow_symlinks=False)
    if (first.st_dev,first.st_ino,first.st_mode,first.st_uid) != (second.st_dev,second.st_ino,second.st_mode,second.st_uid): raise SystemExit(1)
    os.unlink(name,dir_fd=directory)
finally: os.close(directory)
PY
}

FILES=(
    remctl remctl_runtime.py remctl_images.py remctl_serialization.py remctl_smart_lists.py
    remctl_broker.py remctl_capability_policy.py remctl_capabilities.py remctl_mcp.py remctl_events.py remctl_workspace.py remctl_plugin.py remctl_workspace.html remctl-list-symbols.json remctl-list-artwork remctl_mcp_widget.html
    remctl-mcp-icon.png remctl-mcp-icon-512.png
    remctl-bridge remctl-private remctl-permissions remctl-permissions-icon.png
    .remctl-capability-host-app .remctl-capability-host-signing-identity
    .remctl-install-manifest.json
    completions/_remctl completions/_rctl completions/_reminders rctl reminders
)

# Keep the destination path for recovery checks even when removing a legacy agent.
ORIGINAL_AGENT_PATH="$AGENT_PATH"

# Recognize an unmigrated prefix-based agent only through the signed app marker.
LEGACY_AGENT_PATH="$PREFIX/Library/LaunchAgents/$AGENT_LABEL.plist"
if [[ -z "${REMCTL_LAUNCH_AGENT_DIR:-}" && "$AGENT_PATH" != "$LEGACY_AGENT_PATH" &&
      "$(cat "$APP_PATH/Contents/Resources/remctl-capability-host-launch-agent-path" 2>/dev/null || true)" == "$LEGACY_AGENT_PATH" ]]; then
    [[ ! -e "$AGENT_PATH" && ! -L "$AGENT_PATH" ]] || fail "Both old and new LaunchAgent paths exist; nothing was removed."
    AGENT_PATH="$LEGACY_AGENT_PATH"
    app_owned || fail "The legacy LaunchAgent does not match a valid signed installation."
    if [[ -e "$AGENT_PATH" || -L "$AGENT_PATH" ]]; then
        agent_owned || fail "The legacy LaunchAgent does not match a valid signed installation."
    fi
fi

# The service for other devices has its file here; see install.sh.
HTTP_AGENT_PATH="$HOME/Library/LaunchAgents/net.macstories.remctl.mcp-http.plist"
[[ "$SKIP_LAUNCHSERVICES" != "1" ]] || HTTP_AGENT_PATH="$LAUNCH_AGENT_DIR/net.macstories.remctl.mcp-http.plist"

# An interrupted install owns the recovery decision. Never delete either side.
check_backup() {
    [[ -e "$1.remctl-transaction-backup" || -L "$1.remctl-transaction-backup" ]] || return 0
    echo -e "${RED}ERROR:${RESET} Unresolved installer backup found: $1.remctl-transaction-backup" >&2
    echo "An earlier install stopped before it finished. Paste this command in Terminal to move its leftover files to the Trash, then run the uninstaller again:" >&2
    echo >&2
    backup_cleanup_command "${BIN_DIRS[@]}" ${RECORDED_BIN_DIR:+"$RECORDED_BIN_DIR"} "$CLIENT_DIR" "$APP_DIR" "$LAUNCH_AGENT_DIR" \
        "$(dirname "$ORIGINAL_AGENT_PATH")" "$(dirname "$LEGACY_AGENT_PATH")" "$(dirname "$HTTP_AGENT_PATH")" >&2
    exit 1
}
# The one command that moves an interrupted install's leftovers to the Trash,
# over the given folders that exist. People paste it; the uninstaller never runs it.
backup_cleanup_command() {
    local dir seen=$'\n'
    printf 'find'
    for dir in "$@"; do
        [[ -d "$dir" && "$seen" != *$'\n'"$dir"$'\n'* ]] || continue
        seen+="$dir"$'\n'; printf ' %q' "$dir"
    done
    printf ' %s\n' "-maxdepth 2 -name '*.remctl-transaction-backup' -prune -exec mv -f {} ~/.Trash/ \;"
}
check_backup "$APP_PATH"; check_backup "$AGENT_PATH"; check_backup "$ORIGINAL_AGENT_PATH"; check_backup "$LEGACY_AGENT_PATH"; check_backup "$HTTP_AGENT_PATH"
for bin_dir in "${BIN_DIRS[@]}" ${RECORDED_BIN_DIR:+"$RECORDED_BIN_DIR"}; do
    for name in "${FILES[@]}"; do check_backup "$bin_dir/$name"; done
done
for name in "${FILES[@]}"; do
    case "$name" in rctl|reminders) continue ;; esac
    check_backup "$CLIENT_DIR/$name"
done

echo ""; echo -e "${BOLD}RemCTL Uninstaller${RESET}"
if [[ "$DRY_RUN" == "1" ]]; then echo -e "${YELLOW}(dry run; nothing will be changed)${RESET}"; fi
echo ""

# Validate every structured or special artifact before deleting simpler files.
# This makes a foreign app, plist, or socket a pre-write failure.
OWNED_BIN_COUNT=0
WRITE_DIRS=()
for bin_dir in "${BIN_DIRS[@]}"; do
    if bin_owned "$bin_dir"; then OWNED_BIN_COUNT=$((OWNED_BIN_COUNT + 1)); WRITE_DIRS+=("$bin_dir"); fi
done
CLIENT_OWNED=0
if client_owned; then CLIENT_OWNED=1; OWNED_BIN_COUNT=$((OWNED_BIN_COUNT + 1))
elif [[ -e "$CLIENT_MANIFEST" || -L "$CLIENT_MANIFEST" || -e "$CLIENT_DIR/remctl" || -L "$CLIENT_DIR/remctl" ]]; then
    fail "RemCTL's files in $CLIENT_DIR don't match its install record (listed above); nothing was removed. Move the listed files out of that folder, or reinstall RemCTL, then run the uninstaller again."
fi
if [[ "$OWNED_BIN_COUNT" -eq 0 ]]; then
    if [[ -e "$APP_PATH" || -L "$APP_PATH" || -e "$AGENT_PATH" || -L "$AGENT_PATH" || -e "$SOCKET_PATH" || -L "$SOCKET_PATH" ]]; then
        fail "Capability-host artifacts exist without an exact installer ownership marker; nothing was removed. Move any files listed above out of your bin folder and run the uninstaller again."
    fi
fi
if [[ -e "$AGENT_PATH" || -L "$AGENT_PATH" ]]; then
    agent_owned || fail "Refusing to remove a LaunchAgent that does not match the RemCTL contract: $AGENT_PATH"
fi
if [[ -e "$APP_PATH" || -L "$APP_PATH" ]]; then
    app_owned || fail "Refusing to remove an app that does not match the RemCTL contract: $APP_PATH"
fi
if [[ -e "$SOCKET_PATH" || -L "$SOCKET_PATH" ]]; then
    socket_owned || fail "Refusing to remove a foreign or unsafe socket object at $SOCKET_PATH"
fi
if [[ "$SKIP_LAUNCHSERVICES" != "1" && -d "$APP_PATH" ]]; then
    [[ -x "$LSREGISTER" ]] || fail "LaunchServices registration tool is unavailable; nothing was changed."
fi

# The links in ~/bin that lead to the commands (2.12.0 and later), or straight to the
# client folder: an upgrade that couldn't write to ~/bin left those as they were.
HOME_LINKS=()
if [[ "$CLIENT_OWNED" == "1" && -n "$RECORDED_BIN_DIR" && ! "$HOME/bin" -ef "$RECORDED_BIN_DIR" ]]; then
    for name in remctl rctl reminders; do
        [[ -L "$HOME/bin/$name" ]] || continue
        case "$(readlink "$HOME/bin/$name")" in
            "$RECORDED_BIN_DIR/remctl"|"$CLIENT_DIR/remctl") HOME_LINKS+=("$HOME/bin/$name") ;;
            remctl) if [[ -L "$HOME/bin/remctl" && "$(readlink "$HOME/bin/remctl")" == "$CLIENT_DIR/remctl" ]]; then HOME_LINKS+=("$HOME/bin/$name"); fi ;;
        esac
    done
fi
# Whether the recorded commands folder still has this install's command. A remctl
# there that belongs to something else stays, with its short names.
recorded_command_owned() {
    [[ -n "$RECORDED_BIN_DIR" && -L "$RECORDED_BIN_DIR/remctl" && "$(readlink "$RECORDED_BIN_DIR/remctl")" == "$CLIENT_DIR/remctl" ]]
}
# The first folder in a tree whose contents this user can't remove, if any.
closed_folder() {
    "$UNINSTALL_PYTHON" -B -I -S - "$1" <<'PY'
import os, sys
def stop(folder): print(folder); sys.exit()
if not os.path.islink(sys.argv[1]):
    for folder, folders, files in os.walk(sys.argv[1], onerror=lambda error: stop(error.filename)):
        if (folders or files) and not os.access(folder, os.R_OK | os.W_OK | os.X_OK): stop(folder)
PY
}
cannot_write() {
    fail "Nothing was removed: RemCTL has files in $1, and you can't write to it. Check who owns that folder and its permissions, then run the uninstaller again."
}
# Every folder something is about to leave must let this user write, or the
# uninstall would stop halfway.
if [[ "$CLIENT_OWNED" == "1" ]]; then WRITE_DIRS+=("$CLIENT_DIR"); fi
# So far these are folders with RemCTL's own files, some of them one level down.
for folder in ${WRITE_DIRS[@]+"${WRITE_DIRS[@]}"}; do
    for nested in "$folder/completions" "$folder/__pycache__"; do
        # An empty one goes with its parent's permission alone.
        if [[ -d "$nested" && -z "$(find "$nested" -maxdepth 0 -empty 2>/dev/null)" ]]; then WRITE_DIRS+=("$nested"); fi
    done
done
if [[ ${#HOME_LINKS[@]} -gt 0 ]]; then WRITE_DIRS+=("$HOME/bin"); fi
if [[ "$CLIENT_OWNED" == "1" ]] && recorded_command_owned; then WRITE_DIRS+=("$RECORDED_BIN_DIR"); fi
if [[ -f "$AGENT_PATH" ]]; then WRITE_DIRS+=("$(dirname "$AGENT_PATH")"); fi
REMOVED_TREES=()
if [[ -d "$APP_PATH" ]]; then REMOVED_TREES+=("$APP_PATH"); fi
if [[ "$OWNED_BIN_COUNT" -gt 0 && "$KEEP_CONFIG" != "1" && -d "$CONFIG_DIR" ]]; then REMOVED_TREES+=("$CONFIG_DIR"); fi
for folder in ${REMOVED_TREES[@]+"${REMOVED_TREES[@]}"}; do
    WRITE_DIRS+=("$(dirname "$folder")")
    closed="$(closed_folder "$folder")"
    if [[ -n "$closed" ]]; then cannot_write "$closed"; fi
done
for folder in ${WRITE_DIRS[@]+"${WRITE_DIRS[@]}"}; do
    [[ ! -d "$folder" || ( -w "$folder" && -x "$folder" ) ]] || cannot_write "$folder"
done

# Never stop a job unless its installed plist proves the exact executable and
# socket contract. Never publish removals until launchd proves the job stopped.
if [[ "$SKIP_LAUNCHSERVICES" != "1" ]] && job_loaded; then
    agent_owned || fail "The loaded $AGENT_LABEL job has no exact installer-owned plist; refusing to stop it."
    if [[ "$DRY_RUN" == "1" ]]; then
        echo -e "  ${YELLOW}would stop${RESET} $AGENT_LABEL"
    else
        echo -e "${BLUE}→${RESET} Stopping $AGENT_LABEL..."
        stop_job || fail "The capability host did not stop; no files were removed."
    fi
fi

REMOVED=0
if [[ "$SKIP_LAUNCHSERVICES" != "1" && -d "$APP_PATH" ]]; then
    if [[ "$DRY_RUN" == "1" ]]; then
        echo -e "  ${YELLOW}would unregister${RESET} $APP_PATH"
    else
        "$LSREGISTER" -u "$APP_PATH" >/dev/null || fail "Could not unregister the capability host. The service was stopped, but no files or socket were removed."
    fi
fi

if [[ -e "$SOCKET_PATH" || -L "$SOCKET_PATH" ]]; then
    if [[ "$DRY_RUN" == "1" ]]; then
        echo -e "  ${YELLOW}would remove stopped socket${RESET} $SOCKET_PATH"
    else
        safe_remove_socket || fail "The socket is still live or changed identity after service stop; no files were removed."
        echo -e "  ${GREEN}removed${RESET} $SOCKET_PATH"
    fi
    REMOVED=$((REMOVED + 1))
fi

remove_file() {
    local path="$1"
    if [[ -e "$path" || -L "$path" ]]; then
        if [[ -d "$path" && ! -L "$path" ]]; then
            echo -e "  ${DIM}left unexpected directory${RESET} $path"
            return
        fi
        if [[ "$DRY_RUN" == "1" ]]; then echo -e "  ${YELLOW}would remove${RESET} $path"
        else rm -f -- "$path"; echo -e "  ${GREEN}removed${RESET} $path"; fi
        REMOVED=$((REMOVED + 1))
    fi
}
remove_empty_dir() {
    local path="$1"
    if [[ -d "$path" && ! -L "$path" ]]; then
        if [[ -z "$(find "$path" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]]; then
            if [[ "$DRY_RUN" == "1" ]]; then echo -e "  ${YELLOW}would remove empty dir${RESET} $path"
            elif rmdir -- "$path" 2>/dev/null; then echo -e "  ${GREEN}removed empty dir${RESET} $path"
            else echo -e "  ${DIM}left empty dir${RESET} $path"; fi
            REMOVED=$((REMOVED + 1))
        fi
    fi
}
remove_alias() {
    local path="$1"
    if [[ -L "$path" ]]; then
        local target; target="$(readlink "$path")"
        if [[ "$target" == "remctl" ]]; then remove_file "$path"
        else echo -e "  ${DIM}left unrelated symlink${RESET} $path"; fi
    fi
}

# An early RemCTL's files that no install record lists stay, as they do in an update.
name_unrecorded_files() {
    local name names=""
    [[ ! -e "$1/.remctl-install-manifest.json" && ! -L "$1/.remctl-install-manifest.json" ]] || return 0
    while IFS= read -r name; do
        case "$name" in remctl|rctl|reminders) continue ;; esac
        if [[ -e "$1/$name" || -L "$1/$name" ]]; then names+="${names:+, }$name"; fi
    done < <(printf '%s\n' "${FILES[@]}" | LC_ALL=C sort)
    [[ -z "$names" ]] || echo "Unused files from an older RemCTL stay in $1: $names"
}

REMOVED_BIN_DIRS=()
for bin_dir in "${BIN_DIRS[@]}"; do
    bin_owned "$bin_dir" || continue
    [[ -d "$bin_dir" ]] || continue
    REMOVED_BIN_DIRS+=("$bin_dir")
    echo -e "${BLUE}→${RESET} Checking $bin_dir"
    for name in "${FILES[@]}"; do
        case "$name" in rctl|reminders|.remctl-install-manifest.json) continue ;; esac
        remove_file "$bin_dir/$name"
    done
    for module in remctl_runtime remctl_images remctl_serialization remctl_smart_lists remctl_broker remctl_capability_policy remctl_capabilities remctl_mcp remctl_events remctl_workspace remctl_plugin; do
        for cache_path in "$bin_dir/__pycache__/${module}.cpython-"*.pyc; do
            [[ -e "$cache_path" || -L "$cache_path" ]] && remove_file "$cache_path"
        done
    done
    remove_alias "$bin_dir/rctl"; remove_alias "$bin_dir/reminders"
    remove_empty_dir "$bin_dir/completions"
    remove_empty_dir "$bin_dir/__pycache__"
    # Keep ownership evidence until every artifact it describes is gone.
    remove_file "$bin_dir/.remctl-install-manifest.json"
done

if [[ "$CLIENT_OWNED" == "1" ]]; then
    echo -e "${BLUE}→${RESET} Checking $CLIENT_DIR"
    if [[ -n "$RECORDED_BIN_DIR" ]]; then REMOVED_BIN_DIRS+=("$RECORDED_BIN_DIR"); fi
    if [[ ${#HOME_LINKS[@]} -gt 0 ]]; then
        for link in "${HOME_LINKS[@]}"; do remove_file "$link"; done
        REMOVED_BIN_DIRS+=("$HOME/bin")
    fi
    for folder in ${REMOVED_BIN_DIRS[@]+"${REMOVED_BIN_DIRS[@]}"}; do name_unrecorded_files "$folder"; done
    # The commands' links, only where they still point at this install.
    if recorded_command_owned; then
        remove_file "$RECORDED_BIN_DIR/remctl"
        remove_alias "$RECORDED_BIN_DIR/rctl"; remove_alias "$RECORDED_BIN_DIR/reminders"
    fi
    for name in "${FILES[@]}"; do
        case "$name" in rctl|reminders|.remctl-install-manifest.json) continue ;; esac
        remove_file "$CLIENT_DIR/$name"
    done
    for module in remctl_runtime remctl_images remctl_serialization remctl_smart_lists remctl_broker remctl_capability_policy remctl_capabilities remctl_mcp remctl_events remctl_workspace remctl_plugin; do
        for cache_path in "$CLIENT_DIR/__pycache__/${module}.cpython-"*.pyc; do
            [[ -e "$cache_path" || -L "$cache_path" ]] && remove_file "$cache_path"
        done
    done
    remove_empty_dir "$CLIENT_DIR/completions"
    remove_empty_dir "$CLIENT_DIR/__pycache__"
    # Keep ownership evidence until every artifact it describes is gone.
    remove_file "$CLIENT_MANIFEST"
    remove_empty_dir "$CLIENT_DIR"
fi

# The two lines install.sh added to the login shell's profile (add_to_terminal_path
# in remctl_runtime.py). They stay while the commands folder holds anything else:
# MailCTL and PhotoCTL use the same folder, and may rely on RemCTL's line.
remove_path_lines() {
    "$UNINSTALL_PYTHON" -B -I -S - "$1" "$DRY_RUN" <<'PY'
import os, sys
folder, dry_run = sys.argv[1].rstrip("/"), sys.argv[2] == "1"
home = os.path.expanduser("~")
entry = "$HOME" + folder[len(home):] if folder.startswith(home + "/") else folder
marker = b"# Added by the RemCTL installer"
added = {f'export PATH="$PATH:{entry}"'.encode(), f'fish_add_path --path --append "{entry}"'.encode()}
# ZDOTDIR, XDG_CONFIG_HOME, or the login shell may have changed since the install.
fish = [os.path.join(base, "fish/conf.d/remctl.fish") for base in (os.environ.get("XDG_CONFIG_HOME"), home + "/.config") if base]
posix = [os.path.join(os.environ.get("ZDOTDIR") or home, ".zprofile")]
posix += [os.path.join(home, name) for name in (".zprofile", ".bash_profile", ".bash_login", ".profile")]
try: others = [name for name in os.listdir(folder) if name != ".DS_Store"]
except (FileNotFoundError, NotADirectoryError): others = []
except OSError: others = None  # It can't be listed, so it may hold other commands.
if dry_run and others:
    others = [name for name in others if name not in ("remctl", "rctl", "reminders")]
for profile in dict.fromkeys(posix + fish):
    try:
        with open(profile, "rb") as file: lines = file.read().splitlines(keepends=True)
        kept, index = [], 0
        while index < len(lines):
            if lines[index].rstrip(b"\r\n") == marker and index + 1 < len(lines) and lines[index + 1].rstrip(b"\r\n") in added:
                index += 2
            else:
                kept.append(lines[index]); index += 1
        if len(kept) == len(lines): continue
        if others is None:
            print(f"  kept {folder} on PATH in {profile}, because that folder can't be listed")
        elif others:
            print(f"  kept {folder} on PATH in {profile}, because other commands are in that folder")
        elif dry_run:
            print(f"  would remove {folder} from PATH in {profile}")
        else:
            if profile in fish and not kept: os.unlink(profile)
            else:
                # Written in place, so the file keeps its permissions and links.
                with open(profile, "r+b") as file: file.write(b"".join(kept)); file.truncate()
            print(f"  removed {folder} from PATH in {profile}")
    except FileNotFoundError: continue
    except OSError as error: print(f"  could not take {folder} off PATH in {profile}: {error}", file=sys.stderr)
PY
}
for bin_dir in ${REMOVED_BIN_DIRS[@]+"${REMOVED_BIN_DIRS[@]}"}; do remove_path_lines "$bin_dir"; done

if [[ -e "$AGENT_PATH" || -L "$AGENT_PATH" ]]; then
    agent_owned || fail "Refusing to remove a LaunchAgent that does not match the RemCTL contract: $AGENT_PATH"
    remove_file "$AGENT_PATH"
fi

if [[ -e "$APP_PATH" || -L "$APP_PATH" ]]; then
    app_owned || fail "Refusing to remove an app that does not match the RemCTL contract: $APP_PATH"
    if [[ "$DRY_RUN" == "1" ]]; then echo -e "  ${YELLOW}would remove${RESET} $APP_PATH"
    else rm -rf -- "$APP_PATH"; echo -e "  ${GREEN}removed${RESET} $APP_PATH"; fi
    REMOVED=$((REMOVED + 1))
fi

remove_empty_dir "$SUPPORT_DIR"

if [[ "$OWNED_BIN_COUNT" -eq 0 ]]; then
    [[ -d "$CONFIG_DIR" ]] && echo -e "${DIM}Keeping unowned config directory: $CONFIG_DIR${RESET}"
elif [[ "$KEEP_CONFIG" == "1" ]]; then
    echo -e "${DIM}Keeping config directory: $CONFIG_DIR${RESET}"
elif [[ -d "$CONFIG_DIR" ]]; then
    safe_config_dir || fail "Refusing to remove suspicious config path: $CONFIG_DIR"
    if [[ "$DRY_RUN" == "1" ]]; then echo -e "  ${YELLOW}would remove config dir${RESET} $CONFIG_DIR"
    else rm -rf -- "$CONFIG_DIR"; echo -e "  ${GREEN}removed config dir${RESET} $CONFIG_DIR"; fi
    REMOVED=$((REMOVED + 1))
fi

echo ""
if [[ "$DRY_RUN" == "1" ]]; then echo -e "${GREEN}${BOLD}Dry run complete.${RESET}"
elif [[ "$REMOVED" == "0" ]]; then echo -e "${YELLOW}Nothing found to remove.${RESET}"
else echo -e "${GREEN}${BOLD}Done.${RESET} RemCTL-owned files and service artifacts removed."; fi
echo -e "${DIM}The signed host's Full Disk Access, Reminders, and Automation grants were not reset. Revoke them in System Settings if desired.${RESET}"
