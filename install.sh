#!/bin/bash
# Install the notarized release, or build a complete free local generation.

set -euo pipefail

ORIGINAL_ARGS=("$@")
BOOTSTRAP=0
ADD_TO_PATH=0
RUN_DOCTOR=0
DRY_RUN=0
ADOPT_EXISTING=0
COMPLETION_SHELL="auto"
PREBUILT_APP=""
FROM_SOURCE=0
ALLOW_LOCAL_BUILD=0
MIGRATE_SIGNING=0
BUILD_OUTPUT=""
NON_INTERACTIVE=0
RELEASE_VERSION=""

usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --from-source               Build for free with a persistent local certificate
  --prebuilt APP              Install an already-built Capability Host app
  --release VERSION           Download exactly this release (for example 2.9.0), not the latest
  --allow-local-build         Accept an explicitly selected local development build
  --migrate-signing           Allow an identity change; permissions may need onboarding
  --build-output DIRECTORY   Choose the new source-build output directory
  --bootstrap                 Create config and start guided setup in an interactive terminal
  --add-to-path               Let Terminal find remctl: add the commands folder to the end of
                              PATH in your login shell's profile, without asking
  --doctor                    Run `remctl doctor` after an authorized upgrade/reinstall
  --dry-run                   Build and verify without publishing or starting the service,
                              and say whether the real install would ask for a password
  --non-interactive           Never prompt or call sudo; exit 77, changing nothing, if a
                              password is needed (with --dry-run, exit 77 if it would be)
  --adopt-existing-install    Adopt exact 1.7.1 without asking, or a reviewed prerelease host
  --shell-completions SHELL   Install completions for auto, zsh, bash, fish, or none (default: auto)
  -h, --help                  Show this help text

Environment:
  PREFIX                      Install root (default: $HOME, or the existing install's)
  REMCTL_BIN_DIR              Commands folder for remctl, rctl, reminders (default: ~/.local/bin,
                              or PREFIX/bin if you set PREFIX)
  REMCTL_APP_DIR              App directory (default: PREFIX/Applications)
  REMCTL_LAUNCH_AGENT_DIR     LaunchAgent directory (default: HOME/Library/LaunchAgents)
  REMCTL_CAPABILITY_PYTHON    Protected Python 3.13+ used by the signed host
  REMCTL_CODESIGN_IDENTITY    Stable signing identity (explicit selection wins)
  REMCTL_SIGNING_DIRECTORY    Persistent free-build key (default: Library/Application Support/RemCTL Signing)

Only the three commands go in the commands folder; the rest of RemCTL goes in
PREFIX/Library/Application Support/RemCTL/Client. Without PREFIX,
REMCTL_BIN_DIR, or REMCTL_APP_DIR, an upgrade keeps the location you chose
before. Before 2.12.0 the commands went in ~/bin by default; an upgrade moves
them to ~/.local/bin and leaves links in ~/bin, so the old paths keep working.

The default downloads the notarized release. --from-source needs Xcode Command
Line Tools but no Apple account or paid membership. Both include Python and ask
for an administrator password to install its protected copy under /Library/RemCTL.
The installer verifies the complete app before replacing the previous generation.

For scheduled updates, add --non-interactive. If the release's protected Python
is new to this Mac, it stops before changing anything and exits with status 77;
run the installer once in Terminal to enter the password. --dry-run
--non-interactive gives the same answer without installing.

In Terminal, the installer offers to upgrade an exact RemCTL 1.7.1 in place, or
to move an older install's files to the Trash. Use --adopt-existing-install to
upgrade 1.7.1 without a terminal, or to adopt a 2.0 prerelease host after you
have inspected every existing RemCTL path. Keep the same PREFIX and overrides.
Never adopt unknown, modified, or foreign files.
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --from-source) FROM_SOURCE=1; shift ;;
        --prebuilt) [[ $# -ge 2 ]] || { echo "Missing app path" >&2; exit 2; }; PREBUILT_APP="$2"; shift 2 ;;
        --allow-local-build) ALLOW_LOCAL_BUILD=1; shift ;;
        --migrate-signing) MIGRATE_SIGNING=1; shift ;;
        --build-output) [[ $# -ge 2 ]] || exit 2; BUILD_OUTPUT="$2"; shift 2 ;;
        --bootstrap) BOOTSTRAP=1; shift ;;
        --add-to-path) ADD_TO_PATH=1; shift ;;
        --doctor) RUN_DOCTOR=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --non-interactive) NON_INTERACTIVE=1; shift ;;
        --release) [[ $# -ge 2 ]] || { echo "Missing release version" >&2; exit 2; }; RELEASE_VERSION="$2"; shift 2 ;;
        --adopt-existing-install) ADOPT_EXISTING=1; shift ;;
        --shell-completions)
            [[ $# -ge 2 ]] || { echo "Missing value for --shell-completions" >&2; exit 2; }
            COMPLETION_SHELL="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done
if [[ "$BOOTSTRAP" == "1" && "$RUN_DOCTOR" == "1" ]]; then
    echo "ERROR: --bootstrap and --doctor cannot be combined. Run './install.sh --bootstrap', then 'remctl onboard', complete any Full Disk Access step, and run 'remctl doctor'." >&2
    exit 2
fi
case "$COMPLETION_SHELL" in auto|zsh|bash|fish|none) ;; *) echo "Invalid completion shell: $COMPLETION_SHELL" >&2; exit 2 ;; esac
if [[ -n "$RELEASE_VERSION" && ! "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Invalid release version: $RELEASE_VERSION (use a version such as 2.9.0)" >&2
    exit 2
fi
if [[ -n "$RELEASE_VERSION" && "$FROM_SOURCE" == "1" ]]; then
    echo "--release installs a downloaded release; to build one yourself, check out its tag and use --from-source." >&2
    exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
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
EXISTING_INSTALL=""; FOUND_BIN_DIR=""
if [[ -z "${PREFIX:-}" && -z "${REMCTL_BIN_DIR:-}" && -z "${REMCTL_APP_DIR:-}" ]] && EXISTING_INSTALL="$(find_existing_install)"; then
    PREFIX="$(sed -n '1p' <<< "$EXISTING_INSTALL")"
    REMCTL_APP_DIR="$(sed -n '2p' <<< "$EXISTING_INSTALL")"
    FOUND_BIN_DIR="$(sed -n '3p' <<< "$EXISTING_INSTALL")"
    FOUND_BIN_DIR="${FOUND_BIN_DIR:-$PREFIX/bin}"
fi
# The commands go in ~/.local/bin. Until 2.12.0 they went in ~/bin, and nothing
# recorded whether somebody had chosen that folder, so an unmarked ~/bin is the
# old default and moves. Since 2.12.0 the install record says when it was chosen
# (binDirChosen). Any other folder was chosen, and stays.
LOCAL_BIN="$HOME/.local/bin"; HOME_BIN="$HOME/bin"
BIN_DIR_CHOSEN=1
if [[ -n "${REMCTL_BIN_DIR:-}" ]]; then BIN_DIR="$REMCTL_BIN_DIR"
elif [[ -n "$FOUND_BIN_DIR" && ( "$PREFIX" != "$HOME" || "$FOUND_BIN_DIR" != "$HOME_BIN" ||
        "$(/usr/bin/plutil -extract binDirChosen raw -o - "$PREFIX/Library/Application Support/RemCTL/Client/.remctl-install-manifest.json" 2>/dev/null || true)" == "true" ) ]]; then
    BIN_DIR="$FOUND_BIN_DIR"
    [[ "$BIN_DIR" != "$LOCAL_BIN" ]] || BIN_DIR_CHOSEN=0
elif [[ -n "${PREFIX:-}" && -z "$EXISTING_INSTALL" ]]; then BIN_DIR="$PREFIX/bin"
else BIN_DIR="$LOCAL_BIN"; BIN_DIR_CHOSEN=0
fi
PREFIX="${PREFIX:-$HOME}"
while [[ "$BIN_DIR" == */ && "$BIN_DIR" != "/" ]]; do BIN_DIR="${BIN_DIR%/}"; done
if [[ -n "$EXISTING_INSTALL" && ( "$PREFIX" != "$HOME" || "$REMCTL_APP_DIR" != "$HOME/Applications" || "$BIN_DIR" != "$LOCAL_BIN" ) ]]; then
    echo "Upgrading the RemCTL installed with commands in $FOUND_BIN_DIR and the app in $REMCTL_APP_DIR."
fi
APP_DIR="${REMCTL_APP_DIR:-$PREFIX/Applications}"
CONFIG_BASE="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_DIR="${REMCTL_CONFIG_DIR:-$CONFIG_BASE/remctl}"
APP_NAME="RemCTL Capability Host.app"
APP_PATH="$APP_DIR/$APP_NAME"
HOST_EXECUTABLE="$APP_PATH/Contents/MacOS/RemCTL Capability Host"
AGENT_PATH="$LAUNCH_AGENT_DIR/$AGENT_LABEL.plist"
OLD_AGENT_PATH="$AGENT_PATH"
SOCKET_PATH="$PREFIX/Library/Application Support/RemCTL/capability-host.sock"
# The commands folder holds only remctl, rctl, and reminders. Everything they
# run lives in a private folder beside the host's socket. Before 2.7.3 all of
# it sat in the commands folder, which the "legacy" paths below describe.
CLIENT_DIR="$PREFIX/Library/Application Support/RemCTL/Client"
IDENTITY_MARKER="$CLIENT_DIR/.remctl-capability-host-signing-identity"
OWNERSHIP_MANIFEST="$CLIENT_DIR/.remctl-install-manifest.json"
# The commands folder the last install recorded (2.7.3 and later).
PREVIOUS_BIN_DIR="$(/usr/bin/plutil -extract binDir raw -o - "$OWNERSHIP_MANIFEST" 2>/dev/null || true)"
[[ "$PREVIOUS_BIN_DIR" == /* && "$PREVIOUS_BIN_DIR" != *$'\n'* ]] || PREVIOUS_BIN_DIR=""
# Whether a folder holds the files RemCTL kept beside its command before 2.7.3.
has_old_layout() {
    [[ -e "$1/remctl" || -L "$1/remctl" ]] && [[ -e "$1/remctl_runtime.py" || -e "$1/.remctl-install-manifest.json" ]]
}
# Whether this user can create files in a folder, or create the folder itself.
usable_folder() {
    local folder="$1"
    while [[ ! -e "$folder" && ! -L "$folder" && "$folder" == /*/* ]]; do folder="${folder%/*}"; done
    [[ -d "$folder" && -w "$folder" && -x "$folder" ]]
}
# OLD_BIN_DIR is where the installed commands are now: BIN_DIR, or ~/bin when
# this install moves them. When one folder is a link to the other, nothing moves.
OLD_BIN_DIR="$BIN_DIR"
if [[ "$BIN_DIR" == "$LOCAL_BIN" && "$PREFIX" == "$HOME" && ! "$HOME_BIN" -ef "$LOCAL_BIN" ]]; then
    if [[ "${PREVIOUS_BIN_DIR:-$FOUND_BIN_DIR}" == "$HOME_BIN" ]]; then OLD_BIN_DIR="$HOME_BIN"
    elif [[ "$BIN_DIR_CHOSEN" == "0" && -z "$PREVIOUS_BIN_DIR$FOUND_BIN_DIR" ]] && has_old_layout "$HOME_BIN"; then OLD_BIN_DIR="$HOME_BIN"
    fi
fi
if [[ "$OLD_BIN_DIR" != "$BIN_DIR" && "$BIN_DIR_CHOSEN" == "0" ]] && ! usable_folder "$BIN_DIR"; then
    echo "RemCTL's commands stay in $OLD_BIN_DIR, because $BIN_DIR can't be written. A later upgrade moves them once it can."
    BIN_DIR="$OLD_BIN_DIR"
fi
LEGACY_IDENTITY_MARKER="$OLD_BIN_DIR/.remctl-capability-host-signing-identity"
# A source build keeps the certificate recorded by the last install, wherever it is.
PRESERVED_IDENTITY_MARKER="$IDENTITY_MARKER"
if [[ ! -f "$IDENTITY_MARKER" && -f "$LEGACY_IDENTITY_MARKER" ]]; then PRESERVED_IDENTITY_MARKER="$LEGACY_IDENTITY_MARKER"; fi
SKIP_LAUNCHSERVICES="${REMCTL_SKIP_LAUNCHSERVICES:-0}"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

RED='\033[38;2;224;47;55m'; GREEN='\033[38;2;97;187;70m'; YELLOW='\033[38;2;253;181;21m'
BLUE='\033[38;2;0;157;220m'; BOLD='\033[1m'; DIM='\033[2m'; RESET='\033[0m'
fail() { echo -e "${RED}ERROR:${RESET} $*" >&2; exit 1; }
[[ ! -L "$PRESERVED_IDENTITY_MARKER" ]] || fail "Refusing a linked signing identity marker: $PRESERVED_IDENTITY_MARKER"

[[ "$(uname -s 2>/dev/null || true)" == "Darwin" ]] || fail "RemCTL supports macOS only."
NATIVE_ARCH="$(uname -m 2>/dev/null || true)"
case "$NATIVE_ARCH" in arm64|x86_64) ;; *) fail "Unsupported architecture: ${NATIVE_ARCH:-unknown}" ;; esac
MACOS_TARGET="$NATIVE_ARCH-apple-macosx14.0"
if [[ "$FROM_SOURCE" == "1" && -n "$PREBUILT_APP" ]]; then fail "Choose --from-source or --prebuilt, not both."; fi
if [[ "$FROM_SOURCE" == "1" ]]; then
    command -v python3 >/dev/null || fail "Install Xcode Command Line Tools with xcode-select --install, then retry."
    BUILD_OUTPUT="${BUILD_OUTPUT:-$SCRIPT_DIR/.build/source-$(date +%Y%m%d-%H%M%S)-$$}"
    build_args=(--output "$BUILD_OUTPUT")
    if [[ -n "${REMCTL_CODESIGN_IDENTITY:-}" ]]; then build_args+=(--identity "$REMCTL_CODESIGN_IDENTITY"); fi
    if [[ -z "${REMCTL_CODESIGN_IDENTITY:-}" && -f "$PRESERVED_IDENTITY_MARKER" && "$MIGRATE_SIGNING" != "1" ]]; then
        build_args+=(--preserve-identity "$(cat "$PRESERVED_IDENTITY_MARKER")")
    fi
    if [[ -n "${REMCTL_SIGNING_DIRECTORY:-}" ]]; then build_args+=(--signing-directory "$REMCTL_SIGNING_DIRECTORY"); fi
    python3 "$SCRIPT_DIR/scripts/build_distribution.py" "${build_args[@]}"
    PREBUILT_APP="$BUILD_OUTPUT/$APP_NAME"
    ALLOW_LOCAL_BUILD=1
fi
if [[ -z "$PREBUILT_APP" && "$SKIP_LAUNCHSERVICES" != "1" && -z "${REMCTL_CAPABILITY_PYTHON:-}" ]]; then
    exec "$SCRIPT_DIR/scripts/download_release.sh" ${ORIGINAL_ARGS[@]+"${ORIGINAL_ARGS[@]}"}
fi
[[ -z "$RELEASE_VERSION" || -n "$PREBUILT_APP" ]] || fail "--release downloads a release, so it can't be combined with REMCTL_CAPABILITY_PYTHON or a test install."
# Run as root, by sudo or the macOS administrator dialog. It copies the app into a
# folder only root can open, checks that copy's signature, and runs only the copy,
# so root never runs a file that the user's other processes can change. The
# requirement ($1), the app ($2), and its name ($3) are arguments, never script text.
ROOT_INSTALL_SCRIPT='set -eu
work=$(/usr/bin/mktemp -d /private/var/root/remctl-install.XXXXXX)
cleanup() { /bin/rm -rf "$work"; }
trap cleanup EXIT
trap "exit 1" HUP INT TERM
/usr/bin/ditto "$2" "$work/$3"
/usr/bin/codesign --verify --deep --strict -R "$1" "$work/$3"
"$work/$3/Contents/MacOS/RemCTL Capability Host" --install-python-runtime'
# macOS asks for the name and password itself, so neither reaches the installer.
ADMIN_DIALOG='on run argv
    set command to "/bin/sh -c " & quoted form of item 1 of argv & " remctl-install"
    repeat with argument in rest of argv
        set command to command & " " & quoted form of argument
    end repeat
    do shell script command with prompt "RemCTL needs an administrator to install its protected copy of Python." with administrator privileges
end run'
is_administrator() { /usr/sbin/dseditgroup -o checkmember -m "$(id -un)" admin >/dev/null 2>&1; }

# Install the app's protected Python. sudo only takes this account's own password,
# so an account that isn't an administrator gets the macOS dialog instead.
install_protected_python() {
    local requirement="$1" output
    if is_administrator; then
        /usr/bin/sudo /bin/sh -c "$ROOT_INSTALL_SCRIPT" remctl-install "$requirement" "$PREBUILT_APP" "$APP_NAME"
        return
    fi
    echo "This account isn't an administrator, so macOS will ask for an administrator's name and password, once, to install RemCTL's protected Python. The dialog says \"osascript\". Everything else is installed for this account only."
    if output="$(/usr/bin/osascript -e "$ADMIN_DIALOG" "$ROOT_INSTALL_SCRIPT" "$requirement" "$PREBUILT_APP" "$APP_NAME" 2>&1)"; then
        printf '%s\n' "$output"
        return
    fi
    # -128 is Cancel. -60007 is a wrong password, or a dialog that couldn't appear.
    case "$output" in *"(-128)"*|*"(-60007)"*) ;; *) printf '%s\n' "$output" >&2 ;; esac
    fail "Nothing was changed. RemCTL's protected Python needs an administrator. Run the installer again on this Mac's own screen, not over SSH, and enter an administrator's name and password."
}

PREBUILT_COPY=""
if [[ -n "$PREBUILT_APP" ]]; then
    PREBUILT_APP="$(cd "$PREBUILT_APP" && pwd -P)"
    [[ "$(basename "$PREBUILT_APP")" == "$APP_NAME" ]] || fail "Unexpected app name."
    # Verify and run only a private copy. sudo may not see an app on a disk
    # image the user mounted (macOS 27.2), and a copy can't change after its checks.
    # Name it before it exists, so a signal at any point still finds and removes it.
    PREBUILT_COPY="${TMPDIR:-/tmp}/remctl-prebuilt.$$.$RANDOM$RANDOM"
    mkdir_failed=0; trap '[[ "$mkdir_failed" == "1" ]] || rm -rf -- "$PREBUILT_COPY"' EXIT
    mkdir -m 700 "$PREBUILT_COPY" || { mkdir_failed=1; fail "Could not create $PREBUILT_COPY."; }
    /usr/bin/ditto "$PREBUILT_APP" "$PREBUILT_COPY/$APP_NAME" || fail "Could not copy $PREBUILT_APP."
    PREBUILT_APP="$PREBUILT_COPY/$APP_NAME"
    /usr/bin/codesign --verify --deep --strict -R '=identifier "net.macstories.remctl.capability-host"' "$PREBUILT_APP" || fail "Invalid app signature."
    if [[ "$ALLOW_LOCAL_BUILD" != "1" ]]; then
        app_requirement='=identifier "net.macstories.remctl.capability-host" and anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists and certificate leaf[subject.OU] = "4W35M4UN6R"'
        /usr/bin/codesign --verify --strict -R "$app_requirement" "$PREBUILT_APP" || fail "The download is not signed with RemCTL's Developer ID."
        /usr/sbin/spctl --assess --type execute "$PREBUILT_APP" || fail "macOS did not accept this distribution. Use a notarized RemCTL release."
    else
        signature="$(/usr/bin/codesign -dvvv "$PREBUILT_APP" 2>&1)"
        [[ "$signature" == *"Authority="* && "$signature" != *"Signature=adhoc"* ]] || fail "A local build needs a certificate signature to preserve permission identity."
        # No publisher to pin, so root accepts exactly this build.
        app_requirement="=cdhash H\"$(sed -n 's/^CDHash=//p' <<<"$signature")\""
    fi
    # The checks passed, so drop the browser's download mark. macOS 27 would stop
    # the background host on its own "Are you sure you want to open it?" question.
    /usr/bin/xattr -dr com.apple.quarantine "$PREBUILT_APP" 2>/dev/null || true
    distribution="$PREBUILT_APP/Contents/Resources/distribution.json"
    [[ "$(/usr/bin/plutil -extract format raw "$distribution")" == "1" ]] || fail "Unsupported distribution format."
    [[ "$(/usr/bin/plutil -extract architecture raw "$distribution")" == "$NATIVE_ARCH" ]] || fail "Release architecture mismatch."
    if [[ -n "$RELEASE_VERSION" ]]; then
        app_version="$(/usr/bin/plutil -extract version raw "$distribution")"
        [[ "$app_version" == "$RELEASE_VERSION" ]] || fail "This app is RemCTL $app_version, not the requested $RELEASE_VERSION."
    fi
    CAPABILITY_PYTHON="$(cat "$PREBUILT_APP/Contents/Resources/remctl-capability-python-path")"
    [[ "$CAPABILITY_PYTHON" =~ ^/Library/RemCTL/Python/[0-9a-f]{64}/bin/python3\.13$ ]] || fail "Unexpected protected Python path."
    host_binary="$PREBUILT_APP/Contents/MacOS/RemCTL Capability Host"
    if [[ "$DRY_RUN" == "1" && "$(id -u)" == "0" ]]; then
        # As root the host's runtime step installs, and a dry run changes nothing.
        echo "Dry run: running as root, so the protected Python runtime would install without a password."
    elif [[ "$DRY_RUN" == "1" || "$SKIP_LAUNCHSERVICES" != "1" ]]; then
        # The signed host verifies and reuses an installed runtime without
        # elevation. As this user it changes nothing, and exits 77 when the
        # runtime is new to this Mac, because only an administrator can add one.
        if runtime_result="$("$host_binary" --install-python-runtime 2>&1)"; then
            printf '%s\n' "$runtime_result"
        else
            runtime_status=$?
            [[ "$runtime_status" == "77" ]] || fail "$runtime_result"
            if [[ "$NON_INTERACTIVE" == "1" ]]; then
                echo -e "${RED}ERROR:${RESET} Nothing was changed. This release's protected Python is new to this Mac, and installing it needs an administrator password, which --non-interactive never asks for. Run the installer once in Terminal." >&2
                exit 77
            elif [[ "$DRY_RUN" == "1" ]]; then
                if is_administrator; then credentials="an administrator password"; else credentials="an administrator's name and password"; fi
                echo "Dry run: this release's protected Python is new to this Mac, so installing it would ask for $credentials."
            else
                install_protected_python "$app_requirement"
            fi
        fi
    fi
    if [[ "$DRY_RUN" == "1" || "$SKIP_LAUNCHSERVICES" == "1" ]]; then
        CAPABILITY_PYTHON="$PREBUILT_APP/Contents/Resources/Python/bin/python3.13"
    fi
    REMCTL_CAPABILITY_PYTHON="$CAPABILITY_PYTHON"
else
for tool in swiftc clang codesign plutil security; do
    command -v "$tool" >/dev/null 2>&1 || fail "$tool is required. Install Xcode Command Line Tools."
done

REQUIRED_SOURCES=(
    remctl remctl_runtime.py remctl_images.py remctl_serialization.py remctl_smart_lists.py
    remctl_broker.py remctl_capability_policy.py remctl_capabilities.py remctl_mcp.py remctl_events.py remctl_workspace.py remctl_plugin.py remctl_mcp_widget.html remctl_workspace.html
    remctl-bridge.swift remctl-permissions.swift remctl-private.m remctl-capability-host.swift
    remctl-capability-host-Info.plist remctl-capability-host-launchagent.plist
    scripts/build_capability_archive.py scripts/render_list_badges.swift assets/remctl.icns
    .agents/plugins/marketplace.json plugins/remctl/plugin.json plugins/remctl/mcp.json
)
for source_name in "${REQUIRED_SOURCES[@]}"; do
    [[ -f "$SCRIPT_DIR/$source_name" && ! -L "$SCRIPT_DIR/$source_name" ]] || fail "Missing required source: $source_name"
done
fi

# Test mode is isolated by both a non-home prefix and disabled LaunchServices.
# HOME may be a test's own folder; the account's real home never qualifies.
CAPABILITY_SIMULATION=0
LOGIN_HOME="$(eval "echo ~$(id -un)")"
if [[ "$SKIP_LAUNCHSERVICES" == "1" && ( "$PREFIX" != "$HOME" || ! "$HOME" -ef "$LOGIN_HOME" ) ]]; then
    CAPABILITY_SIMULATION=1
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
elif [[ "$SKIP_LAUNCHSERVICES" == "1" ]]; then
    fail "REMCTL_SKIP_LAUNCHSERVICES is allowed only with a non-home PREFIX."
fi
# A simulation may only reuse a found install inside its own temp PREFIX.
if [[ "$CAPABILITY_SIMULATION" == "1" && -n "${EXISTING_INSTALL:-}" && ( "$BIN_DIR" != "$PREFIX"/* || "$APP_DIR" != "$PREFIX"/* ) ]]; then
    fail "Temp-prefix simulation keeps every found destination under PREFIX."
fi
if [[ "${REMCTL_TEST_PUBLISH_FAIL_AT:-0}" != "0" && "$CAPABILITY_SIMULATION" != "1" ]]; then
    fail "REMCTL_TEST_PUBLISH_FAIL_AT is restricted to temp-prefix simulation."
fi
if [[ "${REMCTL_TEST_ROLLBACK_FAIL_AT:-0}" != "0" && "$CAPABILITY_SIMULATION" != "1" ]]; then
    fail "REMCTL_TEST_ROLLBACK_FAIL_AT is restricted to temp-prefix simulation."
fi
if [[ "$LAUNCH_AGENT_DIR" != "$HOME/Library/LaunchAgents" && "$CAPABILITY_SIMULATION" != "1" ]]; then
    echo "WARNING: launchd does not load $LAUNCH_AGENT_DIR at login. Use $HOME/Library/LaunchAgents for automatic startup." >&2
fi
[[ -n "$CONFIG_DIR" && "$CONFIG_DIR" == /* && "$CONFIG_DIR" != "/" && "$CONFIG_DIR" != "$HOME" && "$CONFIG_DIR" != "$CONFIG_BASE" && "$(basename "$CONFIG_DIR")" == "remctl" ]] || \
    fail "Refusing suspicious config path: $CONFIG_DIR"

CAPABILITY_PYTHON="${REMCTL_CAPABILITY_PYTHON:-}"
if [[ -z "$CAPABILITY_PYTHON" ]]; then
    for candidate in \
        /Library/Frameworks/Python.framework/Versions/3.13/bin/python3 \
        /Library/Frameworks/Python.framework/Versions/3.14/bin/python3 \
        /usr/local/bin/python3.13 /usr/local/bin/python3.14 \
        /opt/homebrew/bin/python3.13 /opt/homebrew/bin/python3.14
    do
        if [[ -x "$candidate" ]] && "$candidate" -I -S -c 'import sys; raise SystemExit(0 if sys.version_info >= (3,13) else 1)' >/dev/null 2>&1; then
            CAPABILITY_PYTHON="$candidate"; break
        fi
    done
fi
if [[ "$CAPABILITY_SIMULATION" == "1" && -z "$CAPABILITY_PYTHON" ]]; then CAPABILITY_PYTHON="$(command -v python3 || true)"; fi
[[ -n "$CAPABILITY_PYTHON" ]] || fail "A protected Python 3.13+ is required. Set REMCTL_CAPABILITY_PYTHON."
CAPABILITY_PYTHON="$("$CAPABILITY_PYTHON" -B -I -S -c 'import os,sys; print(os.path.realpath(sys.executable))' 2>/dev/null || true)"
[[ -n "$CAPABILITY_PYTHON" ]] || fail "REMCTL_CAPABILITY_PYTHON is not executable."

unset REMCTL_PREBUILT_DRY_RUN
if [[ -n "$PREBUILT_APP" && "$DRY_RUN" == "1" ]]; then export REMCTL_PREBUILT_DRY_RUN=1; fi
# Validate the interpreter before creating any destination directories.
if ! "$CAPABILITY_PYTHON" -B -I -S - "$CAPABILITY_PYTHON" "$CAPABILITY_SIMULATION" <<'PY'
import grp, os, pwd, shlex, stat, subprocess, sys
candidate, simulation = sys.argv[1:]
candidate = os.path.realpath(candidate)
def no_acl(path):
    try:
        result = subprocess.run(["/bin/ls", "-lde", path], stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, env={"LC_ALL":"C", "PATH":"/usr/bin:/bin"}, timeout=5)
    except (OSError, subprocess.SubprocessError): return False
    return result.returncode == 0 and len(result.stdout.splitlines()) == 1
def root_only_wheel():
    if 0 in {os.getgid(), os.getegid(), *os.getgroups()}: return False
    try:
        wheel, root = grp.getgrgid(0), pwd.getpwuid(0)
        if wheel.gr_name != "wheel" or root.pw_gid != 0: return False
        if any(pwd.getpwnam(name).pw_uid != 0 for name in wheel.gr_mem): return False
    except KeyError: return False
    return not any(item.pw_gid == 0 and item.pw_uid != 0 for item in pwd.getpwall())
wheel_safe = root_only_wheel()
def reject_path(path, reason, metadata=None):
    details = ""
    if metadata is not None:
        details = f" (uid={metadata.st_uid}, gid={metadata.st_gid}, mode={stat.S_IMODE(metadata.st_mode):04o})"
    print(f"Protected Python check failed: {path}{details}: {reason}.", file=sys.stderr)
    if reason == "writable by a non-root group":
        print(f"Remove group write permission: sudo chmod g-w {shlex.quote(path)}", file=sys.stderr)
        print("Other paths may need the same repair. See docs/installation.md before changing a whole framework.", file=sys.stderr)
    return False
def protected(path):
    current = os.path.realpath(path)
    while True:
        try: metadata = os.stat(current)
        except OSError as exc: return reject_path(current, str(exc))
        mode = stat.S_IMODE(metadata.st_mode)
        if metadata.st_uid != 0: return reject_path(current, "not owned by root", metadata)
        if mode & 0o002: return reject_path(current, "writable by everyone", metadata)
        if mode & 0o020 and not (metadata.st_gid == 0 and wheel_safe):
            return reject_path(current, "writable by a non-root group", metadata)
        if not no_acl(current): return reject_path(current, "has an extended ACL or its ACL could not be checked", metadata)
        parent = os.path.dirname(current)
        if parent == current: return True
        current = parent
def import_root_protected(path):
    current = os.path.realpath(path)
    while True:
        try: os.stat(current)
        except FileNotFoundError:
            parent = os.path.dirname(current)
            if parent == current: return False
            current = parent
            continue
        except OSError as exc: return reject_path(current, str(exc))
        return protected(current)
try: metadata = os.stat(candidate)
except OSError as exc:
    reject_path(candidate, str(exc))
    raise SystemExit(1)
valid = (sys.version_info >= (3,13) and os.path.isabs(candidate)
    and candidate == os.path.realpath(sys.executable) and stat.S_ISREG(metadata.st_mode)
    and os.access(candidate, os.X_OK))
if not valid:
    reject_path(candidate, "requires the canonical executable of a Python 3.13+ runtime", metadata)
if simulation != "1" and os.environ.get("REMCTL_PREBUILT_DRY_RUN") != "1":
    valid = valid and protected(candidate)
    valid = valid and all(import_root_protected(entry) for entry in sys.path if entry)
raise SystemExit(0 if valid else 1)
PY
then
    fail "The capability host requires a canonical protected Python 3.13+ with root-owned, non-writable ancestry and no extended ACLs."
fi

# Read the public protocol constant as syntax, without importing or executing
# any runtime module during installation.
POLICY_SOURCE="$SCRIPT_DIR/remctl_capability_policy.py"
[[ -z "$PREBUILT_APP" ]] || POLICY_SOURCE="$PREBUILT_APP/Contents/Resources/Client/remctl_capability_policy.py"
if ! POLICY_PROTOCOL_VERSION="$("$CAPABILITY_PYTHON" -B -I -S - "$POLICY_SOURCE" <<'PY'
import ast, pathlib, sys
tree = ast.parse(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
values = []
for node in tree.body:
    if isinstance(node, ast.Assign):
        if any(isinstance(target, ast.Name) and target.id == "PROTOCOL_VERSION" for target in node.targets):
            values.append(node.value)
    elif isinstance(node, ast.AnnAssign):
        if isinstance(node.target, ast.Name) and node.target.id == "PROTOCOL_VERSION":
            values.append(node.value)
if len(values) != 1:
    raise SystemExit("expected one PROTOCOL_VERSION assignment")
try:
    value = ast.literal_eval(values[0])
except (TypeError, ValueError):
    raise SystemExit("PROTOCOL_VERSION must be a literal integer") from None
if type(value) is not int or not 1 <= value <= 2**31 - 1:
    raise SystemExit("PROTOCOL_VERSION must be a positive literal integer")
print(value)
PY
)"; then
    fail "Could not read the capability protocol version from remctl_capability_policy.py."
fi

# Select a stable identity in explicit, preserved, auto-detected order.
SIGNING_SOURCE=""; SIGNING_IDENTITY="${REMCTL_CODESIGN_IDENTITY:-}"
if [[ -n "$PREBUILT_APP" ]]; then
    SIGNING_SOURCE="verified prebuilt app"; SIGNING_IDENTITY="prebuilt"
elif [[ -n "$SIGNING_IDENTITY" ]]; then
    SIGNING_SOURCE="REMCTL_CODESIGN_IDENTITY"
elif [[ -f "$PRESERVED_IDENTITY_MARKER" && ! -L "$PRESERVED_IDENTITY_MARKER" ]]; then
    SIGNING_IDENTITY="$(sed -n '1p' "$PRESERVED_IDENTITY_MARKER")"
    [[ "$(wc -l < "$PRESERVED_IDENTITY_MARKER" | tr -d ' ')" -le 1 ]] || fail "Invalid preserved signing identity marker."
    SIGNING_SOURCE="preserved marker"
else
    SIGNING_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/^[[:space:]]*[0-9][0-9]*) \([0-9A-F][0-9A-F]*\) "Apple Development:.*$/\1/p' | head -n 1)"
    if [[ -n "$SIGNING_IDENTITY" ]]; then
        SIGNING_SOURCE="auto-detected Apple Development identity"
    elif [[ "$CAPABILITY_SIMULATION" == "1" ]]; then
        SIGNING_IDENTITY="-"; SIGNING_SOURCE="ad-hoc temp-prefix simulation"
    else
        fail "No stable Apple Development signing identity was found. Set REMCTL_CODESIGN_IDENTITY."
    fi
fi
[[ -n "$SIGNING_IDENTITY" && "$SIGNING_IDENTITY" != *$'\n'* && "$SIGNING_IDENTITY" != *$'\r'* ]] || fail "Invalid signing identity."
if [[ "$SIGNING_IDENTITY" == "-" && "$CAPABILITY_SIMULATION" != "1" ]]; then fail "Ad-hoc signing is allowed only in isolated temp-prefix simulation."; fi

usable_folder "$BIN_DIR" || fail "Nothing was changed: RemCTL's commands go in $BIN_DIR, and you can't write to it. Check who owns that folder, or choose another one with REMCTL_BIN_DIR."
# The old commands folder can be read-only. Links into the client folder (2.7.3
# and later) go on working there, so they stay as they are.
OLD_BIN_FIXED=0
if [[ "$OLD_BIN_DIR" != "$BIN_DIR" && -e "$OLD_BIN_DIR" && ! -w "$OLD_BIN_DIR" ]]; then
    ! has_old_layout "$OLD_BIN_DIR" || fail "Nothing was changed: the installed RemCTL is in $OLD_BIN_DIR, and you can't write to it. Check who owns that folder, then run the installer again."
    OLD_BIN_FIXED=1
fi
# A short name that belongs to another tool stays that tool's.
short_name_is_ours() {
    [[ ! -e "$1" && ! -L "$1" ]] && return 0
    [[ -L "$1" ]] && [[ "$(readlink "$1")" == "remctl" || "$(readlink "$1")" == "$BIN_DIR/remctl" ||
        "$1" -ef "$CLIENT_DIR/remctl" || "$1" -ef "$OLD_BIN_DIR/remctl" ]]
}
SHORT_NAMES=()
for name in rctl reminders; do
    if short_name_is_ours "$BIN_DIR/$name"; then SHORT_NAMES+=("$name")
    else echo -e "${YELLOW}$BIN_DIR/$name belongs to something else, so it stays as it is.${RESET} Use remctl instead."; fi
done

echo ""; echo -e "${BOLD}RemCTL Installer${RESET}"
echo -e "${DIM}Capability Python: $CAPABILITY_PYTHON${RESET}"
echo -e "${DIM}Signing: $SIGNING_SOURCE${RESET}"; echo ""

# The service for other devices always has its file in the home folder, wherever the
# host's is. A simulation stays inside its own folder. The staged copy sits beside
# it, so publishing is a rename.
HTTP_AGENT_PATH="$HOME/Library/LaunchAgents/net.macstories.remctl.mcp-http.plist"
[[ "$CAPABILITY_SIMULATION" != "1" ]] || HTTP_AGENT_PATH="$LAUNCH_AGENT_DIR/net.macstories.remctl.mcp-http.plist"
STAGED_HTTP_AGENT="$HTTP_AGENT_PATH.remctl-stage.$$"
TRANSACTION_ACTIVE=0; COMMITTED=0; OLD_SERVICE_LOADED=0; SERVICE_QUIESCED=0

job_loaded() { launchctl print "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1; }
transport_available() {
    # A failed upgrade from 2.7.2 or earlier restores its broker to the commands folder.
    local client="$CLIENT_DIR"
    [[ -f "$client/remctl_broker.py" ]] || client="$OLD_BIN_DIR"
    REMCTL_CAPABILITY_HOST_APP="$APP_PATH" REMCTL_CAPABILITY_HOST_SOCKET="$SOCKET_PATH" \
        "$CAPABILITY_PYTHON" -B -I -S -c 'import sys; sys.path.insert(0,sys.argv[1]); import remctl_broker; remctl_broker.ping(timeout=10)' "$client" >/dev/null 2>&1
}
wait_for_transport() {
    # Wait for the server to publish its socket before sending one bounded ping.
    # Full status includes permission probes and must not gate installation.
    for _ in {1..150}; do
        if [[ -S "$SOCKET_PATH" ]]; then
            socket_owned || return 1
            transport_available
            return $?
        fi
        sleep 0.2
    done
    return 1
}
stop_job() {
    if job_loaded; then launchctl bootout "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true; fi
    for _ in {1..50}; do job_loaded || return 0; sleep 0.1; done
    return 1
}
bootstrap_job() {
    local plist="$1"
    for _ in {1..10}; do
        if job_loaded || launchctl bootstrap "gui/$(id -u)" "$plist" >/dev/null 2>&1 || job_loaded; then
            # launchd may pend a freshly bootstrapped RunAtLoad job as a
            # "speculative" spawn indefinitely. Without -k this starts it now
            # and leaves an already running host alone.
            launchctl kickstart "gui/$(id -u)/$AGENT_LABEL" >/dev/null 2>&1 || true
            return 0
        fi
        sleep 0.2
    done
    return 1
}
socket_owned() {
    [[ ! -e "$SOCKET_PATH" && ! -L "$SOCKET_PATH" ]] && return 0
    "$CAPABILITY_PYTHON" -B -I -S - "$SOCKET_PATH" <<'PY'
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
    [[ ! -e "$SOCKET_PATH" && ! -L "$SOCKET_PATH" ]] && return 0
    "$CAPABILITY_PYTHON" -B -I -S - "$SOCKET_PATH" <<'PY'
import errno, os, socket, stat, sys
path=sys.argv[1]
parent=os.path.dirname(path)
name=os.path.basename(path)
directory=os.open(parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
try:
    parent_metadata=os.fstat(directory)
    first=os.stat(name, dir_fd=directory, follow_symlinks=False)
    valid=(
        os.path.realpath(parent) == parent
        and stat.S_ISDIR(parent_metadata.st_mode)
        and parent_metadata.st_uid == os.getuid()
        and stat.S_IMODE(parent_metadata.st_mode) == 0o700
        and stat.S_ISSOCK(first.st_mode)
        and first.st_uid == os.getuid()
        and stat.S_IMODE(first.st_mode) == 0o600
    )
    if not valid: raise SystemExit(1)
    probe=socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        probe.settimeout(0.25)
        result=probe.connect_ex(path)
    finally: probe.close()
    if result == 0 or result not in (errno.ECONNREFUSED, errno.ENOENT): raise SystemExit(1)
    second=os.stat(name, dir_fd=directory, follow_symlinks=False)
    if (first.st_dev,first.st_ino,first.st_mode,first.st_uid) != (second.st_dev,second.st_ino,second.st_mode,second.st_uid):
        raise SystemExit(1)
    os.unlink(name, dir_fd=directory)
finally:
    os.close(directory)
PY
}
rollback_publish() {
    [[ "$TRANSACTION_ACTIVE" == "1" ]] || return 0
    if [[ ! -f "$JOURNAL" ]]; then TRANSACTION_ACTIVE=0; return 0; fi
    if ! "$CAPABILITY_PYTHON" -B -I -S - "$JOURNAL" "${REMCTL_TEST_ROLLBACK_FAIL_AT:-0}" "$CAPABILITY_SIMULATION" <<'PY'
import json, os, shutil, sys
path,fail_at_text,simulation=sys.argv[1:]
if fail_at_text != "0" and simulation != "1": raise SystemExit("rollback fault injection is restricted to temp-prefix simulation")
try: fail_at=int(fail_at_text)
except ValueError: raise SystemExit("invalid REMCTL_TEST_ROLLBACK_FAIL_AT")
items=[json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
errors=[]
def remove(path):
    if os.path.isdir(path) and not os.path.islink(path): shutil.rmtree(path)
    else: os.unlink(path)
for index,item in enumerate(reversed(items),1):
    source, destination, backup = item["source"], item["destination"], item["backup"]
    try:
        # A negative index counts from the oldest journal entry (-1 = the app), so a
        # test can target an entry that was actually published regardless of how
        # many pairs a generation carries.
        target = fail_at if fail_at >= 0 else len(items) + 1 + fail_at
        if fail_at and index == target: raise OSError("injected rollback failure")
        if os.path.lexists(backup):
            if os.path.lexists(destination): remove(destination)
            os.replace(backup, destination)
        elif not item["existed"] and not os.path.lexists(source) and os.path.lexists(destination):
            remove(destination)
    except OSError as exc: errors.append(f"{destination}: {exc}")
for item in items:
    destination,backup=item["destination"],item["backup"]
    if os.path.lexists(backup): errors.append(f"backup remains: {backup}")
    if item["existed"] and not os.path.lexists(destination): errors.append(f"restored destination missing: {destination}")
    if not item["existed"] and os.path.lexists(destination): errors.append(f"new destination remains: {destination}")
if errors:
    print("rollback verification failed:\n"+"\n".join(errors),file=sys.stderr)
    raise SystemExit(1)
PY
    then
        return 1
    fi
    TRANSACTION_ACTIVE=0
    return 0
}
cleanup() {
    # Nothing may stop the rollback: a closing window can send HUP twice, and
    # people press Ctrl-C again.
    result=$?; trap '' HUP INT TERM; trap - EXIT
    rollback_ok=1
    if [[ "$result" -ne 0 && "$TRANSACTION_ACTIVE" == "1" ]]; then
        if [[ "$result" == "130" || "$result" == "143" ]]; then echo; echo "Stopped. Putting the previous RemCTL back..."; fi
        if [[ "$CAPABILITY_SIMULATION" != "1" ]]; then
            stop_job || true
            safe_remove_socket || rollback_ok=0
            [[ -x "$LSREGISTER" ]] && "$LSREGISTER" -u "$APP_PATH" >/dev/null 2>&1 || true
        fi
        rollback_publish || rollback_ok=0
    elif [[ "$COMMITTED" == "1" && ( "$result" == "130" || "$result" == "143" ) ]]; then
        echo; echo "Stopped, but RemCTL is installed. Try it: $BIN_DIR/remctl today"
    fi
    if [[ "$result" -ne 0 && "$SERVICE_QUIESCED" == "1" && "$OLD_SERVICE_LOADED" == "1" && "$CAPABILITY_SIMULATION" != "1" ]]; then
        if [[ "$rollback_ok" == "1" && -f "$OLD_AGENT_PATH" ]]; then
            [[ -x "$LSREGISTER" && -d "$APP_PATH" ]] && "$LSREGISTER" -f "$APP_PATH" >/dev/null 2>&1 || true
            recovery_ready=0
            if job_loaded || bootstrap_job "$OLD_AGENT_PATH"; then
                if wait_for_transport; then recovery_ready=1; fi
            fi
            if [[ "$recovery_ready" != "1" ]]; then
                echo -e "${RED}RECOVERY ERROR:${RESET} The previous RemCTL is back, but its background service didn't start. If macOS is asking something about RemCTL, answer that first. Then start the service with these two commands:" >&2
                # %q keeps a path with spaces in one piece when it is pasted.
                printf '  launchctl bootstrap gui/%s %q\n  launchctl kickstart -k gui/%s/%s\n' "$(id -u)" "$OLD_AGENT_PATH" "$(id -u)" "$AGENT_LABEL" >&2
                echo "If the first one says the service is already loaded, go on with the second. 'remctl doctor' shows whether it runs." >&2
            fi
        else
            echo -e "${RED}RECOVERY ERROR:${RESET} Rollback was incomplete. Backups and journal were preserved; do not reinstall until they are resolved. Journal: $JOURNAL" >&2
        fi
    fi
    # Only an incomplete rollback still needs the staged files and the journal. Once
    # the previous files are back they are litter, even if the old service didn't start.
    if [[ "$rollback_ok" == "1" ]]; then
        for stage in "$CLIENT_STAGE" "$APP_STAGE" "$AGENT_STAGE" "$BUILD_STAGE" "$STAGED_HTTP_AGENT"; do
            [[ -z "$stage" ]] || rm -rf -- "$stage"
        done
        # A failed first install leaves the folders it created empty.
        rmdir -- "$CLIENT_DIR/completions" "$CLIENT_DIR" 2>/dev/null || true
        for folder in ${NEW_FOLDERS[@]+"${NEW_FOLDERS[@]}"}; do rmdir -- "$folder" 2>/dev/null || true; done
    else
        echo -e "${RED}RECOVERY ERROR:${RESET} Rollback verification failed. Staging and journal were preserved at $BUILD_STAGE" >&2
    fi
    [[ -z "$PREBUILT_COPY" ]] || rm -rf -- "$PREBUILT_COPY"
    exit "$result"
}
# A trap runs with the status of the last command, which is 0 when TERM or Ctrl-C
# arrives between two steps. Set the status here, or cleanup takes it for a success.
arm_traps() {
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    # Closing the Terminal window sends HUP. Untrapped, bash skipped the rollback and
    # left backups that blocked every later install. The window is gone by then, and
    # Python won't start with its output there.
    trap 'exec >/dev/null 2>&1; exit 129' HUP
}
# Lets a test send a signal at a chosen moment. The waiting process prints, so
# the test knows it has started.
test_wait() {
    [[ "$CAPABILITY_SIMULATION" == "1" && "${REMCTL_TEST_WAIT_AT:-}" == "$1" ]] || return 0
    /bin/sh -c 'echo "test wait: $1"; exec sleep "$2"' sh "$1" "${REMCTL_TEST_WAIT_SECONDS:-30}"
}

# Stage on the same filesystems as destinations so each publish is an atomic rename.
# The commands are links, which publishing creates in place, so the commands folder
# never holds anything else.
CLIENT_STAGE=""; APP_STAGE=""; AGENT_STAGE=""; BUILD_STAGE=""; JOURNAL=""; NEW_FOLDERS=()
arm_traps
if [[ ! -e "$BIN_DIR" ]]; then
    NEW_FOLDERS=("$BIN_DIR")
    [[ -e "$(dirname "$BIN_DIR")" ]] || NEW_FOLDERS+=("$(dirname "$BIN_DIR")")
fi
mkdir -p "$BIN_DIR" "$APP_DIR" "$LAUNCH_AGENT_DIR"
# The socket's folder must stay private to this user; the host checks for 0700.
(umask 077 && mkdir -p "$CLIENT_DIR")
BUILD_STAGE="$(mktemp -d "${TMPDIR:-/tmp}/remctl-build.XXXXXX")"
JOURNAL="$BUILD_STAGE/publish-journal"
CLIENT_STAGE="$(mktemp -d "$CLIENT_DIR/.remctl-stage.XXXXXX")"
APP_STAGE="$(mktemp -d "$APP_DIR/.remctl-app-stage.XXXXXX")"
AGENT_STAGE="$(mktemp -d "$LAUNCH_AGENT_DIR/.remctl-agent-stage.XXXXXX")"
BIN_STAGE="$BUILD_STAGE/bin"; OLD_BIN_STAGE="$BUILD_STAGE/old-bin"
mkdir "$BIN_STAGE" "$OLD_BIN_STAGE"

if [[ -n "$PREBUILT_APP" ]]; then
    STAGED_APP="$APP_STAGE/$APP_NAME"
    /usr/bin/ditto "$PREBUILT_APP" "$STAGED_APP"
    STAGED_RESOURCES="$STAGED_APP/Contents/Resources"
    for item in remctl-bridge remctl-private remctl-permissions remctl-list-artwork remctl-list-symbols.json; do
        cp "$STAGED_RESOURCES/Client/$item" "$CLIENT_STAGE/$item"
    done
else
echo -e "${BLUE}→${RESET} Compiling native helpers..."
swiftc -target "$MACOS_TARGET" -O -framework EventKit -framework Contacts -framework Foundation -o "$CLIENT_STAGE/remctl-bridge" "$SCRIPT_DIR/remctl-bridge.swift"
swiftc -target "$MACOS_TARGET" -O -framework AppKit -framework Foundation -o "$CLIENT_STAGE/remctl-permissions" "$SCRIPT_DIR/remctl-permissions.swift"
clang -fobjc-arc -O -F/System/Library/PrivateFrameworks -framework Foundation -framework AppKit -framework ReminderKit \
    -o "$CLIENT_STAGE/remctl-private" "$SCRIPT_DIR/remctl-private.m"
chmod 755 "$CLIENT_STAGE/remctl-bridge" "$CLIENT_STAGE/remctl-permissions" "$CLIENT_STAGE/remctl-private"

echo -e "${BLUE}→${RESET} Building sealed Python archive..."
ARCHIVE="$BUILD_STAGE/remctl-capability.pyz"
ARCHIVE_MANIFEST="$BUILD_STAGE/remctl-capability-archive-manifest.json"
"$CAPABILITY_PYTHON" -B -I -S "$SCRIPT_DIR/scripts/build_capability_archive.py" \
    --source-root "$SCRIPT_DIR" --output "$ARCHIVE" --manifest-output "$ARCHIVE_MANIFEST"
[[ -s "$ARCHIVE" ]] || fail "Archive builder did not produce an archive."
[[ -s "$ARCHIVE_MANIFEST" ]] || fail "Archive builder did not produce its manifest."

STAGED_APP="$APP_STAGE/$APP_NAME"; STAGED_HOST="$STAGED_APP/Contents/MacOS/RemCTL Capability Host"
STAGED_RESOURCES="$STAGED_APP/Contents/Resources"
mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_RESOURCES/CapabilityRuntime/bin"
cp "$SCRIPT_DIR/remctl-capability-host-Info.plist" "$STAGED_APP/Contents/Info.plist"
cp "$SCRIPT_DIR/assets/remctl.icns" "$STAGED_RESOURCES/remctl.icns"
mkdir -p "$STAGED_RESOURCES/.agents"
cp -R "$SCRIPT_DIR/.agents/plugins" "$STAGED_RESOURCES/.agents/plugins"
cp -R "$SCRIPT_DIR/plugins" "$STAGED_RESOURCES/plugins"
swiftc "$SCRIPT_DIR/scripts/render_list_badges.swift" -o "$CLIENT_STAGE/remctl-list-artwork"
"$CLIENT_STAGE/remctl-list-artwork" "$SCRIPT_DIR/remctl" "$CLIENT_STAGE/remctl-list-symbols.json"
cp "$CLIENT_STAGE/remctl-bridge" "$STAGED_RESOURCES/CapabilityRuntime/bin/remctl-bridge"
cp "$CLIENT_STAGE/remctl-private" "$STAGED_RESOURCES/CapabilityRuntime/bin/remctl-private"
printf '%s\n' "$CAPABILITY_PYTHON" > "$STAGED_RESOURCES/remctl-capability-python-path"
printf '%s\n' "$SOCKET_PATH" > "$STAGED_RESOURCES/remctl-capability-host-socket-path"
printf '%s\n' "$AGENT_PATH" > "$STAGED_RESOURCES/remctl-capability-host-launch-agent-path"
chmod 644 \
    "$STAGED_RESOURCES/remctl-capability-python-path" \
    "$STAGED_RESOURCES/remctl-capability-host-socket-path" \
    "$STAGED_RESOURCES/remctl-capability-host-launch-agent-path"
"$CAPABILITY_PYTHON" -B -I -S - "$STAGED_RESOURCES/remctl-capability-runtime.json" "$CAPABILITY_PYTHON" "$SOCKET_PATH" "$AGENT_PATH" "$POLICY_PROTOCOL_VERSION" <<'PY'
import json, os, sys
path, python, socket, launch_agent, protocol_version = sys.argv[1:]
payload={"bundleIdentifier":"net.macstories.remctl.capability-host","protocolVersion":int(protocol_version),
    "python":python,"socket":socket,"launchAgent":launch_agent,"scope":"complete-protected-cli",
    "helpers":["remctl-bridge","remctl-private"]}
with open(path,"x",encoding="utf-8") as handle:
    json.dump(payload,handle,sort_keys=True,separators=(",",":")); handle.write("\n")
os.chmod(path,0o644)
PY

echo -e "${BLUE}→${RESET} Compiling and signing capability host..."
swiftc -target "$MACOS_TARGET" -O -framework Foundation -framework AppKit -framework CoreServices \
    -framework EventKit -framework Security -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __rctl_pyz \
    -Xlinker "$ARCHIVE" -o "$STAGED_HOST" "$SCRIPT_DIR/remctl-capability-host.swift"
chmod 755 "$STAGED_HOST"
codesign --force --deep --sign "$SIGNING_IDENTITY" "$STAGED_APP" >/dev/null
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"
plutil -lint "$STAGED_APP/Contents/Info.plist" >/dev/null
fi

# Stage the public generation.
for item in remctl remctl_runtime.py remctl_images.py remctl_serialization.py remctl_smart_lists.py \
    remctl_broker.py remctl_capability_policy.py remctl_capabilities.py remctl_mcp.py remctl_events.py remctl_workspace.py remctl_plugin.py remctl_mcp_widget.html remctl_workspace.html
do
    source_root="$SCRIPT_DIR"
    [[ -z "$PREBUILT_APP" ]] || source_root="$STAGED_RESOURCES/Client"
    cp "$source_root/$item" "$CLIENT_STAGE/$item"
done
chmod 755 "$CLIENT_STAGE/remctl"; chmod 644 "$CLIENT_STAGE"/*.py "$CLIENT_STAGE/remctl_mcp_widget.html"
ASSET_SOURCE="$SCRIPT_DIR/assets"
[[ -z "$PREBUILT_APP" ]] || ASSET_SOURCE="$STAGED_RESOURCES/Client"
for icon in remctl-mcp-icon.png remctl-mcp-icon-512.png; do
    if [[ -f "$ASSET_SOURCE/$icon" ]]; then cp "$ASSET_SOURCE/$icon" "$CLIENT_STAGE/$icon"; chmod 644 "$CLIENT_STAGE/$icon"; fi
done
if [[ -f "$ASSET_SOURCE/remctl-permissions-icon.png" ]]; then
    cp "$ASSET_SOURCE/remctl-permissions-icon.png" "$CLIENT_STAGE/remctl-permissions-icon.png"; chmod 644 "$CLIENT_STAGE/remctl-permissions-icon.png"
fi
printf '%s\n' "$APP_PATH" > "$CLIENT_STAGE/.remctl-capability-host-app"
chmod 600 "$CLIENT_STAGE/.remctl-capability-host-app"
if [[ "$SIGNING_IDENTITY" != "-" ]]; then
    CERTIFICATE_PREFIX="$BUILD_STAGE/remctl-signing-certificate"
    codesign -d --extract-certificates="$CERTIFICATE_PREFIX" "$STAGED_APP" >/dev/null 2>&1 || \
        fail "Could not extract the staged host signing certificate."
    [[ -f "${CERTIFICATE_PREFIX}0" && ! -L "${CERTIFICATE_PREFIX}0" ]] || \
        fail "The staged host has no extractable leaf signing certificate."
    LEAF_CERTIFICATE_SHA1="$(/usr/bin/shasum -a 1 "${CERTIFICATE_PREFIX}0" | awk '{print toupper($1)}')"
    [[ "$LEAF_CERTIFICATE_SHA1" =~ ^[0-9A-F]{40}$ ]] || fail "Could not identify the staged host signing certificate."
    echo -e "${DIM}Signing certificate SHA-1: $LEAF_CERTIFICATE_SHA1${RESET}"
    printf '%s\n' "$LEAF_CERTIFICATE_SHA1" > "$CLIENT_STAGE/.remctl-capability-host-signing-identity"
    chmod 600 "$CLIENT_STAGE/.remctl-capability-host-signing-identity"
fi
mkdir -p "$CLIENT_STAGE/completions"
for alias_name in remctl rctl reminders; do
    PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$CLIENT_STAGE/remctl" completion zsh > "$CLIENT_STAGE/completions/_$alias_name"; chmod 644 "$CLIENT_STAGE/completions/_$alias_name"
done
# The commands: remctl points into the private folder, and the aliases point at remctl.
ln -s "$CLIENT_DIR/remctl" "$BIN_STAGE/remctl"
for name in ${SHORT_NAMES[@]+"${SHORT_NAMES[@]}"}; do ln -s remctl "$BIN_STAGE/$name"; done

# Record exact ownership of every public artifact. A filename by itself is never
# evidence that RemCTL owns the object currently at that path. Version 2 adds
# the commands folder and its links; version 1 lived in that folder.
"$CAPABILITY_PYTHON" -B -I -S - "$CLIENT_STAGE" "$CLIENT_STAGE/.remctl-install-manifest.json" "$BIN_STAGE" "$BIN_DIR" "$BIN_DIR_CHOSEN" <<'PY'
import hashlib, json, os, stat, sys
root, output, bin_stage, bin_dir, chosen = sys.argv[1:]
bin_entries = {name: {"type":"symlink", "target":os.readlink(os.path.join(bin_stage, name))}
               for name in sorted(os.listdir(bin_stage))}
entries = {}
for directory, names, files in os.walk(root):
    names.sort(); files.sort()
    for name in files:
        path = os.path.join(directory, name)
        if path == output: continue
        relative = os.path.relpath(path, root)
        metadata = os.lstat(path)
        if stat.S_ISLNK(metadata.st_mode):
            entries[relative] = {"type":"symlink", "target":os.readlink(path)}
        elif stat.S_ISREG(metadata.st_mode):
            with open(path,"rb") as handle:
                digest = hashlib.sha256(handle.read()).hexdigest()
            entries[relative] = {"type":"file", "sha256":digest}
        else: raise SystemExit(f"unsupported staged artifact: {relative}")
payload={"version":2,"entries":entries,"binDir":bin_dir,"binDirChosen":chosen == "1","bin":bin_entries}
with open(output,"x",encoding="utf-8") as handle:
    json.dump(payload,handle,sort_keys=True,separators=(",",":")); handle.write("\n")
os.chmod(output,0o600)
PY

STAGED_AGENT="$AGENT_STAGE/$AGENT_LABEL.plist"
AGENT_TEMPLATE="$SCRIPT_DIR/remctl-capability-host-launchagent.plist"
[[ -z "$PREBUILT_APP" ]] || AGENT_TEMPLATE="$STAGED_RESOURCES/launchagent.plist"
"$CAPABILITY_PYTHON" -B -I -S - "$AGENT_TEMPLATE" "$STAGED_AGENT" "$HOST_EXECUTABLE" "$SOCKET_PATH" <<'PY'
import pathlib, sys
source,destination,host,socket=sys.argv[1:]
value=pathlib.Path(source).read_text(encoding="utf-8")
if value.count("__REMCTL_CAPABILITY_HOST__") != 1 or value.count("__REMCTL_CAPABILITY_HOST_SOCKET__") != 1:
    raise SystemExit("invalid LaunchAgent template placeholders")
pathlib.Path(destination).write_text(value.replace("__REMCTL_CAPABILITY_HOST__",host).replace("__REMCTL_CAPABILITY_HOST_SOCKET__",socket),encoding="utf-8")
PY
chmod 644 "$STAGED_AGENT"
plutil -lint "$STAGED_AGENT" >/dev/null

# The service for other devices (`remctl mcp install tailscale`) keeps its own file,
# and before 2.11.4 that file ran it as background work. Correct that one setting in
# an existing file. One written before 2.7.3 also names the command in its old
# folder; it gets the new path. The file is published with everything else, so a
# failed upgrade puts the old one back. Without a file there is nothing to do.
"$CAPABILITY_PYTHON" -B -I -S - "$HTTP_AGENT_PATH" "$STAGED_HTTP_AGENT" "$BIN_DIR" "$OLD_BIN_DIR" "$PREVIOUS_BIN_DIR" "$([[ "$BIN_DIR" != "$LOCAL_BIN" ]] || echo "$HOME_BIN")" <<'PY'
import os, plistlib, stat, sys
path,output,bin_dir,*old_dirs=sys.argv[1:]
try:
    details=os.lstat(path)
    if not stat.S_ISREG(details.st_mode) or details.st_uid != os.getuid(): raise SystemExit(0)
    with open(path,"rb") as handle: value=plistlib.load(handle)
    ours=value["Label"] == "net.macstories.remctl.mcp-http" and value["ProgramArguments"][-3:] == ["mcp","serve","--http"]
except Exception: raise SystemExit(0)  # Unreadable, or not a file RemCTL wrote: leave it alone.
old_commands={os.path.join(folder,"remctl") for folder in old_dirs if folder}
arguments=[os.path.join(bin_dir,"remctl") if item in old_commands else item for item in value["ProgramArguments"]] if ours else []
if not ours or (value.get("ProcessType") == "Interactive" and arguments == value["ProgramArguments"]): raise SystemExit(0)
value.update(ProcessType="Interactive",ProgramArguments=arguments)
with open(output,"xb") as handle: plistlib.dump(value,handle)
os.chmod(output,stat.S_IMODE(details.st_mode))
PY

installed_agent_owned() {
    local path="${1:-$AGENT_PATH}"
    [[ -f "$path" && ! -L "$path" ]] || return 1
    "$CAPABILITY_PYTHON" -B -I -S - "$path" "$AGENT_LABEL" "$HOST_EXECUTABLE" "$SOCKET_PATH" <<'PY'
import plistlib, sys
path,label,host,socket=sys.argv[1:]
try:
    with open(path,"rb") as handle: value=plistlib.load(handle)
except (OSError, plistlib.InvalidFileException): raise SystemExit(1)
# Before 2.11.4 the file had no ProcessType.
valid = isinstance(value, dict) and value.pop("ProcessType", "Interactive") == "Interactive" and value == {
    "Label": label,
    "ProgramArguments": [host,"--run-capability-host","--socket",socket],
    "RunAtLoad": True, "KeepAlive": True, "LimitLoadToSessionType": "Aqua",
    "Umask": 0o77, "StandardOutPath": "/dev/null", "StandardErrorPath": "/dev/null",
}
valid = valid and type(value["RunAtLoad"]) is bool and type(value["KeepAlive"]) is bool and type(value["Umask"]) is int
raise SystemExit(0 if valid else 1)
PY
}

installed_app_owned() {
    [[ -d "$APP_PATH" && ! -L "$APP_PATH" ]] || return 1
    local info="$APP_PATH/Contents/Info.plist"
    [[ -f "$info" && ! -L "$info" && -x "$HOST_EXECUTABLE" && ! -L "$HOST_EXECUTABLE" ]] || return 1
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$info" 2>/dev/null || true)" == "$AGENT_LABEL" ]] || return 1
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$info" 2>/dev/null || true)" == "RemCTL Capability Host" ]] || return 1
    /usr/bin/codesign --verify --deep --strict "$APP_PATH" >/dev/null 2>&1
}

# Checks one commands folder: where the installed commands are ("installed"), or
# where they are about to move ("new"). `other` is a second remctl path that
# leads to RemCTL. Exits 0 when nothing there is in the way, 6 when `remctl`
# belongs to something else, or 1, 3, 4, or 5 as described below. Writes the names
# of old files that no install record lists to $UNRECORDED, one per line.
UNRECORDED="$BUILD_STAGE/unrecorded-files"
installed_bin_owned() {
    local folder="$2" role=installed other=""
    if [[ "$folder" != "$OLD_BIN_DIR" ]]; then role=new; other="$OLD_BIN_DIR/remctl"
    # Someone's own link to ~/bin/remctl can outlive an uninstalled RemCTL.
    elif [[ "$folder" == "$LOCAL_BIN" && ! -e "$HOME_BIN/remctl" ]]; then other="$HOME_BIN/remctl"; fi
    "$CAPABILITY_PYTHON" -B -I -S - "$folder" "$folder/.remctl-install-manifest.json" "$ADOPT_EXISTING" "$1" "$CLIENT_DIR" "$OWNERSHIP_MANIFEST" "$role" "$other" "$UNRECORDED" <<'PY'
import hashlib, json, os, stat, sys
root, manifest, adopt, app_contract, client, client_manifest, role, other, unrecorded = sys.argv[1:]
# Everything a pre-2.7.3 install kept in the commands folder (root).
managed={
 "remctl","remctl_runtime.py","remctl_images.py","remctl_serialization.py","remctl_smart_lists.py",
 "remctl_broker.py","remctl_capability_policy.py","remctl_capabilities.py","remctl_mcp.py","remctl_events.py","remctl_workspace.py","remctl_plugin.py","remctl_workspace.html",
 "remctl_mcp_widget.html","remctl-mcp-icon.png","remctl-mcp-icon-512.png","remctl-list-symbols.json","remctl-list-artwork","remctl-bridge",
 "remctl-private","remctl-permissions","remctl-permissions-icon.png",
 ".remctl-capability-host-app",".remctl-capability-host-signing-identity",
 "completions/_remctl","completions/_rctl","completions/_reminders","rctl","reminders"}
commands={"remctl","rctl","reminders"}
# Since 2.7.3 the commands folder holds only the three links; the rest is in the client folder.
client_managed=(managed-commands)|{"remctl"}
standard_links={"remctl":{"type":"symlink","target":os.path.join(client,"remctl")},
 "rctl":{"type":"symlink","target":"remctl"},"reminders":{"type":"symlink","target":"remctl"}}
def matches(path, item):
    try: metadata=os.lstat(path)
    except OSError: return False
    if item.get("type") == "symlink":
        return stat.S_ISLNK(metadata.st_mode) and os.readlink(path) == item.get("target")
    if item.get("type") != "file" or not stat.S_ISREG(metadata.st_mode) or stat.S_ISLNK(metadata.st_mode): return False
    with open(path,"rb") as handle: digest=hashlib.sha256(handle.read()).hexdigest()
    return digest == item.get("sha256")
command=os.path.join(root,"remctl")
def leads_to_remctl():
    """Whether `remctl` here is a link to this RemCTL, directly or through another commands folder."""
    ours={os.path.realpath(path) for path in (os.path.join(client,"remctl"),other) if path}
    return os.path.islink(command) and os.path.realpath(command) in ours
# A short name that isn't RemCTL's own link belongs to another tool. The installer
# leaves it alone, so it is no reason to stop.
foreign={name for name in ("rctl","reminders") if os.path.lexists(os.path.join(root,name))
         and not matches(os.path.join(root,name),standard_links[name])}
def read_manifest(path, version):
    metadata=os.lstat(path)
    if (not stat.S_ISREG(metadata.st_mode) or stat.S_ISLNK(metadata.st_mode)
        or metadata.st_uid != os.getuid() or stat.S_IMODE(metadata.st_mode) != 0o600): raise ValueError
    value=json.load(open(path,encoding="utf-8")); entries=value["entries"]
    if value.get("version") != version or not isinstance(entries,dict): raise ValueError
    if not all(isinstance(item,dict) for item in entries.values()): raise ValueError
    return value
def report(status, paths):
    # Paths go to stdout so the caller can offer to move them to the Trash (5).
    if status == 5: print("Ownership mismatch: " + ", ".join(paths), file=sys.stderr)
    print("\n".join(paths))
    raise SystemExit(status)

def leave_unrecorded():
    """An early RemCTL's files, such as those a 1.x install with PREFIX=~/.local left. Nothing uses them, and they stay."""
    names=sorted(name for name in managed-commands if os.path.lexists(os.path.join(root,name)))
    with open(unrecorded,"w",encoding="utf-8") as handle: handle.writelines(name+"\n" for name in names)

def legacy_status(names):
    """The pre-2.7.3 check of the commands folder, for the managed names in `names`."""
    names=names-foreign
    def existing(): return {name for name in names if os.path.lexists(os.path.join(root,name))}
    if os.path.lexists(manifest):
        # A listed file that is gone is fine: the new generation replaces it. Files
        # that changed, or that the manifest doesn't list, are reported (5). An
        # unreadable manifest takes every managed file with it, so the result is a clean install.
        current=existing()
        try:
            entries=read_manifest(manifest,1)["entries"]
            if set(entries) - managed: raise ValueError
            problems=sorted(name for name in current if name not in entries or not matches(os.path.join(root,name),entries[name]))
        except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError):
            problems=sorted(current) + [".remctl-install-manifest.json"]
        return (5 if problems else 0), [os.path.join(root,name) for name in problems]
    present=existing()
    if not present: return 0, []
    # One-time migration for the exact public files shipped by 1.7.1. Native
    # helpers vary by compiler, so the exact legacy script/completion set is the
    # root proof; any new-generation-only path still fails closed.
    legacy={
     "remctl":"82f71a03c10922e7f68601bc6d9e8300d394495330abe2e933d137b5405090dd",
     "remctl_runtime.py":"051cdf8c72134f185f922de6489c3590d7efadfdfcc0158151c8b0508c2eee40",
     "remctl_images.py":"c25523c5e8dca106bd122103b497b653527fa6a2a8e2bc49c57a5549f5782359",
     "remctl_serialization.py":"4a23f4e8b1f5996de9a25788bce41baaf07e0efbb390a05d9ac6be04c8f6d6d9",
     "remctl_smart_lists.py":"81a500c42712e1519c5af15244ec9b55483617aef3ca6a931c800d70fc2e29ee",
     "completions/_remctl":"09539986de7736caeac55741d13281426c79639c8df02b552fc48207aa585c37",
     "completions/_rctl":"2d3bcbc3fcabb3779585b1ac78ccce1d25449b72b24768d095f509487f3f382f",
     "completions/_reminders":"7592287a7643fa9f4ceeedab23193d0216a76498d7f95f91cf40484a7f607ebd"}
    allowed=set(legacy)|{"remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png","rctl","reminders","remctl_mcp.py","remctl_events.py","remctl_workspace.py","remctl_plugin.py","remctl_workspace.html","remctl_mcp_widget.html","remctl-mcp-icon.png","remctl-mcp-icon-512.png","remctl-list-symbols.json","remctl-list-artwork"}
    valid=present <= allowed and set(legacy) <= present
    for name,digest in legacy.items():
        path=os.path.join(root,name)
        valid &= matches(path,{"type":"file","sha256":digest}) or (
            # Preserve the identical alias files accepted by earlier 2.x installers.
            name in ("completions/_rctl","completions/_reminders")
            and matches(path,{"type":"file","sha256":legacy["completions/_remctl"]}))
    for name in {"rctl","reminders"}-foreign: valid &= matches(os.path.join(root,name),{"type":"symlink","target":"remctl"})
    generated=present & {"remctl-bridge","remctl-private","remctl-permissions","remctl-permissions-icon.png"}
    for name in generated - {"remctl-permissions-icon.png"}:
        path=os.path.join(root,name); metadata=os.lstat(path)
        valid &= stat.S_ISREG(metadata.st_mode) and not stat.S_ISLNK(metadata.st_mode) and os.access(path,os.X_OK)
        with open(path,"rb") as handle: valid &= handle.read(4) in (b"\xcf\xfa\xed\xfe",b"\xfe\xed\xfa\xcf")
    paths=[os.path.join(root,name) for name in sorted(present)]
    if app_contract == "1":
        if adopt == "1":
            # Explicit adoption is a human-reviewed escape hatch for prerelease host
            # generations. It validates object types here; the app contract is checked
            # independently before this function is called.
            valid=all(stat.S_ISREG(os.lstat(os.path.join(root,n)).st_mode) for n in present-{"rctl","reminders"})
            valid &= all(matches(os.path.join(root,n),{"type":"symlink","target":"remctl"}) for n in present&{"rctl","reminders"})
        elif generated: valid=False
        if not valid: print("Unmanifested managed paths: " + ", ".join(sorted(present)), file=sys.stderr)
        return (0 if valid else 1), []
    # No host app and no manifest: a 1.x install. Compiled helpers can't be matched
    # by hash, so the caller asks before adopting an exact 1.7.1 (3) and before
    # moving any other old files aside (4).
    if valid and (adopt == "1" or not generated): return 0, []
    return (3 if valid else 4), paths

if role == "new":
    # The commands are about to move here. Only a `remctl` matters: a link to
    # RemCTL, or a second copy that an installer before 2.7.3 recorded. A record
    # that doesn't describe it may be left from a copy that's long gone.
    linked=leads_to_remctl()
    if os.path.lexists(command) and not linked:
        try: recorded=read_manifest(manifest,1)["entries"].get("remctl")
        except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError): recorded=None
        if not recorded or not matches(command,recorded): report(6, [command])
    if os.path.lexists(manifest):
        status, paths = legacy_status(managed-{"remctl"} if linked else managed)
        if status: report(status, paths)
    else: leave_unrecorded()
    raise SystemExit(0)
if os.path.lexists(client_manifest):
    readable=True
    client_present=sorted(name for name in client_managed if os.path.lexists(os.path.join(client,name)))
    try:
        value=read_manifest(client_manifest,2); entries=value["entries"]; links=value["bin"]
        if set(entries) - client_managed or not isinstance(links,dict) or "remctl" not in links or set(links) - commands: raise ValueError
        if not all(isinstance(item,dict) for item in links.values()): raise ValueError
        problems=[os.path.join(client,name) for name in client_present
                  if name not in entries or not matches(os.path.join(client,name),entries[name])]
        expected=links if value.get("binDir") == root else standard_links
    except (OSError,ValueError,KeyError,TypeError,json.JSONDecodeError):
        problems=[os.path.join(client,name) for name in client_present] + [client_manifest]
        expected=standard_links; readable=False
    if os.path.lexists(command) and not matches(command,expected["remctl"]) and not leads_to_remctl(): problems.append(command)
    # Old files left in the commands folder must still match their own manifest, if it has one.
    if readable and not os.path.lexists(manifest): leave_unrecorded()
    else:
        status, paths = legacy_status(managed-commands)
        if status != 0: problems += paths or [os.path.join(root,name) for name in sorted(managed-commands) if os.path.lexists(os.path.join(root,name))]
    if problems: report(5, problems)
    raise SystemExit(0)
# No client folder yet: a pre-2.7.3 install, or none. Client files without a
# manifest can't be verified, so they are reported with the rest.
stray=[os.path.join(client,name) for name in sorted(client_managed) if os.path.lexists(os.path.join(client,name))]
if not os.path.lexists(command) or leads_to_remctl():
    # 2.7.3 links whose install record is gone, for example after the person
    # trashed an unreadable one, or no remctl at all. Links into this client
    # folder are replaced with the same links.
    status, paths = legacy_status(managed-commands)
elif not any(os.path.lexists(os.path.join(root,name)) for name in (managed-commands)|{".remctl-install-manifest.json"}):
    # Every RemCTL kept other files beside its command before 2.7.3.
    report(6, [command])
else:
    status, paths = legacy_status(managed)
# A failure the Trash can't fix stops before anything is moved.
if status == 1: raise SystemExit(1)
if stray: report(5, paths + stray)
if status in (3,4,5): report(status, paths)
raise SystemExit(status)
PY
}

# Upgrade a 1.x install that predates ownership manifests. An exact 1.7.1 is
# adopted in place; unverifiable older files go to the Trash. Both need a yes
# in Terminal; without one, the installer says what to run and changes nothing.
# The files stay where they are until the new version is in place: they are moved
# aside with everything it replaces, so an install that fails puts them back.
TO_TRASH=()
resolve_legacy_install() {
    local status="$1" paths="$2" folder="$3" answer listed new_version
    listed="$(printf '%s\n' "$paths" | paste -sd ',' - | sed 's/,/, /g')"
    new_version="$(sed -n 's/^VERSION = "\(.*\)"$/\1/p' "$CLIENT_STAGE/remctl" | head -1)"
    if [[ "$status" == "3" ]]; then
        echo -e "${YELLOW}RemCTL 1.7.1 is installed in $folder.${RESET} This replaces it with RemCTL ${new_version:-2}. Your settings stay."
        [[ "$DRY_RUN" != "1" ]] || { echo "Dry run: it would be upgraded in place."; return 0; }
        [[ "$NON_INTERACTIVE" != "1" && -t 0 && -t 1 ]] || fail "Nothing was changed. Run the installer in Terminal to confirm, or add --adopt-existing-install."
        read -r -p "Upgrade it? [Y/n] " answer || answer=n
        [[ -z "$answer" || "$answer" =~ ^[Yy] ]] || fail "Nothing was changed."
        ADOPT_EXISTING=1
        return 0
    fi
    if [[ "$status" == "5" ]]; then
        echo -e "${YELLOW}These RemCTL files changed since RemCTL installed them:${RESET}"
    else
        echo -e "${YELLOW}An older RemCTL is installed in $folder, and the installer can't verify its files:${RESET}"
    fi
    echo "  $listed"
    [[ "$DRY_RUN" != "1" ]] || { echo "Dry run: they would be moved to the Trash."; return 0; }
    [[ "$NON_INTERACTIVE" != "1" && -t 0 && -t 1 ]] || fail "Nothing was changed. Run the installer in Terminal to move these files to the Trash, or move them out of their folders yourself."
    read -r -p "Move them to the Trash and install RemCTL ${new_version:-2}? Your settings stay. [y/N] " answer || answer=n
    [[ "$answer" =~ ^[Yy] ]] || fail "Nothing was changed."
    local target
    while IFS= read -r target; do
        [[ -n "$target" ]] || continue
        TO_TRASH+=("$target")
    done <<< "$paths"
}
# Moves the approved files, which the finished install set aside, to the Trash.
# One that can't go there stays beside its old place under a new name.
trash_approved_files() {
    local target kept trash="$HOME/.Trash" stamp number=0; stamp="$(date +%Y%m%d%H%M%S)"
    if [[ "$CAPABILITY_SIMULATION" == "1" ]]; then trash="$PREFIX/.Trash"; mkdir -p "$trash"; fi
    for target in ${TO_TRASH[@]+"${TO_TRASH[@]}"}; do
        [[ -e "$target.remctl-transaction-backup" || -L "$target.remctl-transaction-backup" ]] || continue
        # Two folders can each have a changed file with the same name.
        number=$((number + 1)); kept="$target.remctl-old-$stamp-$number"
        mv "$target.remctl-transaction-backup" "$kept" || continue
        if [[ "$CAPABILITY_SIMULATION" != "1" && -x /usr/bin/trash ]] && /usr/bin/trash "$kept" 2>/dev/null; then continue; fi
        mv -n "$kept" "$trash/" 2>/dev/null; [[ ! -e "$kept" && ! -L "$kept" ]] || echo "Couldn't move an old file to the Trash. It's at $kept"
    done
}

APP_CONTRACT=0
if [[ -e "$AGENT_PATH" || -L "$AGENT_PATH" ]]; then
    installed_agent_owned || fail "Refusing to replace a LaunchAgent that does not match the RemCTL contract: $AGENT_PATH"
fi
if [[ -e "$APP_PATH" || -L "$APP_PATH" ]]; then
    installed_app_owned || fail "Refusing to replace an app that does not match the signed RemCTL contract: $APP_PATH"
    APP_CONTRACT=1
fi
UNRECORDED_PATHS=$'\n'
check_commands_folder() {
    local folder="$1" status=0 paths name names=""
    : > "$UNRECORDED"
    paths="$(installed_bin_owned "$APP_CONTRACT" "$folder")" || status=$?
    case "$status" in
        0) ;;
        3|4|5) resolve_legacy_install "$status" "$paths" "$folder" ;;
        6) fail "Nothing was changed: $folder/remctl isn't part of RemCTL. Move or rename it, then run the installer again, or choose another commands folder with REMCTL_BIN_DIR." ;;
        *) fail "Nothing was changed: RemCTL's files in $folder (listed above) come from an install it can't verify. Move those files out of $folder and run the installer again. For a 2.0 prerelease you have reviewed, add --adopt-existing-install once." ;;
    esac
    while IFS= read -r name; do names+="${names:+, }$name"; UNRECORDED_PATHS+="$folder/$name"$'\n'; done < "$UNRECORDED"
    [[ -z "$names" ]] || echo "Unused files from an older RemCTL stay in $folder: $names"
}
# Look at the new folder before anything from the old one goes to the Trash.
[[ "$OLD_BIN_DIR" == "$BIN_DIR" ]] || check_commands_folder "$BIN_DIR"
check_commands_folder "$OLD_BIN_DIR"
if [[ "$CAPABILITY_SIMULATION" != "1" ]]; then
    new_signature="$(/usr/bin/codesign -d --verbose=4 -r- "$STAGED_APP" 2>&1)" || fail "Could not inspect the staged host signature."
    new_team="$(printf '%s\n' "$new_signature" | sed -n 's/^TeamIdentifier=//p')"
    new_requirement="$(printf '%s\n' "$new_signature" | sed -n 's/^designated => //p')"
    [[ -n "$new_requirement" && -n "${LEAF_CERTIFICATE_SHA1:-}" ]] || \
        fail "The live capability host requires a certificate and stable designated requirement."
    if [[ -z "$new_team" || "$new_team" == "not set" ]]; then
        expected_local_requirement="identifier \"$AGENT_LABEL\" and certificate leaf = H\"$(printf '%s' "$LEAF_CERTIFICATE_SHA1" | tr '[:upper:]' '[:lower:]')\""
        [[ "$new_requirement" == "$expected_local_requirement" ]] || fail "A local build must pin its exact certificate in the designated requirement."
    fi
    if [[ -e "$APP_PATH" || -L "$APP_PATH" ]]; then
        old_signature="$(/usr/bin/codesign -d --verbose=4 -r- "$APP_PATH" 2>&1)" || fail "Could not inspect the installed host signature."
        old_team="$(printf '%s\n' "$old_signature" | sed -n 's/^TeamIdentifier=//p')"
        old_requirement="$(printf '%s\n' "$old_signature" | sed -n 's/^designated => //p')"
        if [[ "$old_team" != "$new_team" || -z "$old_requirement" || "$old_requirement" != "$new_requirement" ]]; then
            [[ "$MIGRATE_SIGNING" == "1" ]] || fail "The signing identity changed. Restore the original certificate, or explicitly use --migrate-signing and repeat permission onboarding."
            echo "Signing identity migration: macOS permissions may need to be granted again." >&2
        fi
    fi
fi

# A stale backup is unresolved recovery state. Detect every one before the old
# service is stopped, and never guess which generation should win.
assert_no_backup() {
    [[ -e "$1.remctl-transaction-backup" || -L "$1.remctl-transaction-backup" ]] || return 0
    echo -e "${RED}ERROR:${RESET} Stale transaction backup blocks install: $1.remctl-transaction-backup" >&2
    echo "An earlier install stopped before it finished. Paste this command in Terminal to move its leftover files to the Trash, then run the installer again:" >&2
    echo >&2
    backup_cleanup_command "$BIN_DIR" "$OLD_BIN_DIR" "$CLIENT_DIR" "$APP_DIR" "$LAUNCH_AGENT_DIR" "$(dirname "$LEGACY_AGENT_PATH")" "$(dirname "$HTTP_AGENT_PATH")" >&2
    exit 1
}
# The one command that moves an interrupted install's leftovers to the Trash,
# over the given folders that exist. People paste it; the installer never runs it.
backup_cleanup_command() {
    local dir seen=$'\n'
    printf 'find'
    for dir in "$@"; do
        [[ -d "$dir" && "$seen" != *$'\n'"$dir"$'\n'* ]] || continue
        seen+="$dir"$'\n'; printf ' %q' "$dir"
    done
    printf ' %s\n' "-maxdepth 2 -name '*.remctl-transaction-backup' -prune -exec mv -f {} ~/.Trash/ \;"
}
# Migrate only the old prefix-based path sealed into this signed installation.
LEGACY_AGENT_PATH="$PREFIX/Library/LaunchAgents/$AGENT_LABEL.plist"
assert_no_backup "$LEGACY_AGENT_PATH"
if [[ "$AGENT_PATH" != "$LEGACY_AGENT_PATH" && -d "$APP_PATH" &&
      "$(cat "$APP_PATH/Contents/Resources/remctl-capability-host-launch-agent-path" 2>/dev/null || true)" == "$LEGACY_AGENT_PATH" ]]; then
    installed_app_owned || fail "The legacy LaunchAgent has no valid signed host."
    [[ "$(cat "$APP_PATH/Contents/Resources/remctl-capability-host-socket-path" 2>/dev/null || true)" == "$SOCKET_PATH" ]] || fail "The legacy host socket does not match this installation."
    if [[ -e "$LEGACY_AGENT_PATH" || -L "$LEGACY_AGENT_PATH" ]]; then
        installed_agent_owned "$LEGACY_AGENT_PATH" || fail "Refusing to migrate a legacy LaunchAgent that does not match the RemCTL contract."
        [[ ! -e "$AGENT_PATH" && ! -L "$AGENT_PATH" ]] || fail "Both old and new LaunchAgent paths exist; resolve the duplicate before migrating."
        OLD_AGENT_PATH="$LEGACY_AGENT_PATH"
    fi
fi
assert_no_backup "$APP_PATH"; assert_no_backup "$AGENT_PATH"; assert_no_backup "$OLD_AGENT_PATH"; assert_no_backup "$HTTP_AGENT_PATH"
# Every path this generation publishes, replaces, or retires, as source and
# destination. An empty source removes the destination; it stays in the
# journal, so a failed install restores it.
PAIRS="$BUILD_STAGE/publish-pairs"; : > "$PAIRS"
add_pair() { printf '%s\0%s\0' "$1" "$2" >> "$PAIRS"; }
add_pair "$STAGED_APP" "$APP_PATH"; add_pair "$STAGED_AGENT" "$AGENT_PATH"
if [[ "$OLD_AGENT_PATH" != "$AGENT_PATH" ]]; then add_pair "" "$OLD_AGENT_PATH"; fi
if [[ -f "$STAGED_HTTP_AGENT" ]]; then add_pair "$STAGED_HTTP_AGENT" "$HTTP_AGENT_PATH"; fi
CLIENT_ITEMS=(
    remctl remctl_runtime.py remctl_images.py remctl_serialization.py remctl_smart_lists.py
    remctl_broker.py remctl_capability_policy.py remctl_capabilities.py remctl_mcp.py remctl_events.py remctl_workspace.py remctl_plugin.py remctl_mcp_widget.html remctl_workspace.html
    remctl-bridge remctl-private remctl-permissions .remctl-capability-host-app
    remctl-mcp-icon.png remctl-mcp-icon-512.png remctl-list-symbols.json remctl-list-artwork remctl-permissions-icon.png
    .remctl-capability-host-signing-identity completions/_remctl completions/_rctl completions/_reminders
)
for item in "${CLIENT_ITEMS[@]}"; do
    if [[ -e "$CLIENT_STAGE/$item" ]]; then add_pair "$CLIENT_STAGE/$item" "$CLIENT_DIR/$item"; fi
done
add_pair "$CLIENT_STAGE/.remctl-install-manifest.json" "$OWNERSHIP_MANIFEST"
for name in remctl ${SHORT_NAMES[@]+"${SHORT_NAMES[@]}"}; do add_pair "$BIN_STAGE/$name" "$BIN_DIR/$name"; done
# Leave a link in ~/bin, so scripts, AI apps, and a PATH that name it keep working.
link_from_home_bin() {
    ln -s "$BIN_DIR/remctl" "$OLD_BIN_STAGE/$1"
    add_pair "$OLD_BIN_STAGE/$1" "$HOME_BIN/$1"
}
if [[ "$OLD_BIN_FIXED" == "1" ]]; then
    echo -e "${YELLOW}RemCTL can't write to $OLD_BIN_DIR, so its old links there stay as they are. They still work.${RESET}"
elif [[ "$OLD_BIN_DIR" != "$BIN_DIR" ]]; then
    for name in remctl rctl reminders; do
        [[ -e "$HOME_BIN/$name" || -L "$HOME_BIN/$name" ]] || continue
        if [[ "$name" == "remctl" ]] || short_name_is_ours "$HOME_BIN/$name"; then link_from_home_bin "$name"; fi
    done
fi
# TEMPORARY, until the Raycast Store has the extension version that also looks in
# ~/.local/bin (raycast/extensions#35550): the current one only looks for
# ~/bin/remctl, so a new install on a Mac with Raycast gets that link too.
if [[ "$BIN_DIR" == "$LOCAL_BIN" && "$BIN_DIR_CHOSEN$APP_CONTRACT" == "00" && -z "$PREVIOUS_BIN_DIR$FOUND_BIN_DIR" &&
      ! -e "$BIN_DIR/remctl" && ! -e "$HOME_BIN/remctl" && ! -L "$HOME_BIN/remctl" && ! "$HOME_BIN" -ef "$BIN_DIR" &&
      ( -d "$HOME/Library/Application Support/com.raycast.macos" || -d "$HOME/Applications/Raycast.app" ||
        ( "$CAPABILITY_SIMULATION" != "1" && -d /Applications/Raycast.app ) ) ]] && usable_folder "$HOME_BIN"; then
    if [[ ! -e "$HOME_BIN" && "$DRY_RUN" != "1" ]]; then NEW_FOLDERS+=("$HOME_BIN"); mkdir "$HOME_BIN"; fi
    link_from_home_bin remctl
fi
# Retire a pre-2.7.3 layout: the ownership check above verified each of these
# files, or the person chose to adopt them. A folder's files that no record lists
# stay. remctl, rctl, and reminders are replaced by the links above. MCP servers already running from the old
# layout read some files from it, so the end of the install says to restart them.
OLD_LAYOUT_RETIRED=0; RETIRED_FOLDERS=()
retire_old_layout() {
    local item
    [[ "$UNRECORDED_PATHS" != *$'\n'"$1/"* ]] || return 0
    for item in "${CLIENT_ITEMS[@]}" .remctl-install-manifest.json; do
        [[ "$item" != "remctl" ]] || continue
        if [[ -e "$1/$item" || -L "$1/$item" ]]; then add_pair "" "$1/$item"; OLD_LAYOUT_RETIRED=1; fi
    done
    if [[ "$OLD_LAYOUT_RETIRED" == "1" ]]; then RETIRED_FOLDERS+=("$1"); fi
}
if [[ "$OLD_BIN_FIXED" != "1" ]]; then retire_old_layout "$OLD_BIN_DIR"; fi
# A second, recorded copy in the folder the commands move to.
if [[ "$OLD_BIN_DIR" != "$BIN_DIR" && -e "$BIN_DIR/.remctl-install-manifest.json" ]]; then retire_old_layout "$BIN_DIR"; fi
# Commands moved to a different folder that somebody chose: retire the old links, if
# they're RemCTL's. Compare the folders themselves, so another spelling of the same
# folder (a trailing slash, a link, different case on a case-insensitive disk) isn't a move.
if [[ -n "$PREVIOUS_BIN_DIR" && "$PREVIOUS_BIN_DIR" != "$OLD_BIN_DIR" && ! "$PREVIOUS_BIN_DIR" -ef "$BIN_DIR" &&
      -L "$PREVIOUS_BIN_DIR/remctl" && "$(readlink "$PREVIOUS_BIN_DIR/remctl")" == "$CLIENT_DIR/remctl" ]]; then
    add_pair "" "$PREVIOUS_BIN_DIR/remctl"
    for name in rctl reminders; do
        if [[ -L "$PREVIOUS_BIN_DIR/$name" && "$(readlink "$PREVIOUS_BIN_DIR/$name")" == "remctl" ]]; then add_pair "" "$PREVIOUS_BIN_DIR/$name"; fi
    done
    # The links an earlier move left in ~/bin follow the commands.
    if [[ "$PREFIX" == "$HOME" && ! "$HOME_BIN" -ef "$BIN_DIR" && ! "$HOME_BIN" -ef "$PREVIOUS_BIN_DIR" ]]; then
        for name in remctl rctl reminders; do
            if [[ -L "$HOME_BIN/$name" && "$(readlink "$HOME_BIN/$name")" == "$PREVIOUS_BIN_DIR/remctl" ]]; then link_from_home_bin "$name"; fi
        done
    fi
fi
# What the person agreed to move to the Trash and nothing above replaces.
for target in ${TO_TRASH[@]+"${TO_TRASH[@]}"}; do
    tr '\0' '\n' < "$PAIRS" | grep -Fxq -- "$target" || add_pair "" "$target"
done
# A stale backup is unresolved recovery state; find it before stopping anything.
# That includes old commands-folder files an interrupted install already moved aside.
while IFS= read -r -d '' source && IFS= read -r -d '' destination; do
    assert_no_backup "$destination"
done < "$PAIRS"
for item in "${CLIENT_ITEMS[@]}" .remctl-install-manifest.json; do assert_no_backup "$BIN_DIR/$item"; assert_no_backup "$OLD_BIN_DIR/$item"; done

if [[ "$DRY_RUN" == "1" ]]; then
    echo -e "${GREEN}Dry run complete.${RESET} The app built and passed strict signature verification."
    exit 0
fi

if [[ "$CAPABILITY_SIMULATION" != "1" ]]; then
    echo -e "${BLUE}→${RESET} Quiescing previous capability host..."
    if job_loaded; then
        installed_agent_owned "$OLD_AGENT_PATH" || fail "The loaded $AGENT_LABEL job has no exact installer-owned plist; refusing to stop it."
        OLD_SERVICE_LOADED=1
    fi
    socket_owned || fail "A capability-host socket exists but is not an exact current-user 0600 socket in its canonical 0700 directory; refusing to stop or overwrite anything."
    SERVICE_QUIESCED=1
    stop_job || fail "The previous capability host did not stop; nothing was published."
    # A host that crashed under RemCTL 2.3 or earlier could leave its broker
    # listening. The new broker code stops it only if it can identify it.
    # Its Python may differ from this install's, so pass the one the old host recorded.
    OLD_HOST_PYTHON="$(cat "$APP_PATH/Contents/Resources/remctl-capability-python-path" 2>/dev/null || true)"
    "$CAPABILITY_PYTHON" -B -I -S -c 'import sys; from pathlib import Path; sys.path.insert(0, sys.argv[1]); import remctl_broker; remctl_broker.stop_orphaned_broker_at(Path(sys.argv[2]), sys.argv[3] or None)' "$CLIENT_STAGE" "$SOCKET_PATH" "$OLD_HOST_PYTHON" >/dev/null 2>&1 || true
    safe_remove_socket || fail "Refusing to remove a foreign or unsafe capability-host socket."
fi

echo -e "${BLUE}→${RESET} Publishing one transactional generation..."
TRANSACTION_ACTIVE=1
"$CAPABILITY_PYTHON" -B -I -S - "$PAIRS" "$JOURNAL" "${REMCTL_TEST_PUBLISH_FAIL_AT:-0}" "$CAPABILITY_SIMULATION" <<'PY'
import json, os, shutil, sys
pairs_path,journal_path,fail_at_text,simulation=sys.argv[1:]
if fail_at_text != "0" and simulation != "1": raise SystemExit("publish fault injection is restricted to temp-prefix simulation")
try: fail_at=int(fail_at_text)
except ValueError: raise SystemExit("invalid REMCTL_TEST_PUBLISH_FAIL_AT")
raw=open(pairs_path,"rb").read().split(b"\0")
if raw and raw[-1] == b"": raw.pop()
if len(raw)%2: raise SystemExit("invalid publish pair stream")
pairs=[(os.fsdecode(raw[i]),os.fsdecode(raw[i+1])) for i in range(0,len(raw),2)]
# Two pairs for one file would back it up twice and lose the original. Name
# folders by device and inode, and names without case, so no other spelling
# of a folder or name hides a duplicate.
seen=set()
for _,destination in pairs:
    parent, name = os.path.dirname(destination), os.path.basename(destination).casefold()
    try:
        details=os.stat(parent); key=(details.st_dev, details.st_ino, name)
    except FileNotFoundError:
        key=(os.path.realpath(parent).casefold(), name)
    if key in seen: raise SystemExit(f"two publish entries for one path: {destination}")
    seen.add(key)
entries=[]
for source,destination in pairs:
    backup=destination+".remctl-transaction-backup"
    if os.path.lexists(backup): raise SystemExit(f"stale transaction backup blocks install: {backup}")
    os.makedirs(os.path.dirname(destination),mode=0o700,exist_ok=True)
    entries.append({"source":source,"destination":destination,"backup":backup,"existed":os.path.lexists(destination)})
with open(journal_path,"x",encoding="utf-8") as journal:
    for entry in entries:
        journal.write(json.dumps(entry,sort_keys=True)+"\n"); journal.flush(); os.fsync(journal.fileno())
for index,((source,destination),entry) in enumerate(zip(pairs,entries),1):
    if entry["existed"]: os.replace(destination,entry["backup"])
    if source and os.path.islink(source):
        # A command. Its folder can be on another disk, where a rename would fail.
        target=os.readlink(source); os.unlink(source); os.symlink(target,destination)
    elif source: os.replace(source,destination)
    # A negative number counts from the last pair, however many a generation has.
    if fail_at and index == (fail_at if fail_at > 0 else len(pairs)+1+fail_at): raise OSError("injected publish failure")
PY

if [[ "$CAPABILITY_SIMULATION" != "1" ]]; then
    echo -e "${BLUE}→${RESET} Starting and verifying capability host..."
    [[ -x "$LSREGISTER" ]] || fail "LaunchServices registration tool is unavailable; restoring the previous generation."
    "$LSREGISTER" -f "$APP_PATH" >/dev/null || fail "LaunchServices could not register the capability host; restoring the previous generation."
    bootstrap_job "$AGENT_PATH" || fail "launchd did not accept the new capability host after bounded retries; restoring the previous generation."
    wait_for_transport || fail "The new capability host did not become ready; restoring the previous generation."
fi
test_wait host

# Commit only after transport health. Until here the EXIT trap can restore every
# file. From this point the new service is authoritative; backup cleanup is
# best-effort so a cleanup error cannot trigger a partial rollback.
# These last steps take a moment and must not stop halfway: a leftover backup
# blocks the next install, and the service for other devices would stay off. So
# Ctrl-C, TERM, and a closing window wait. Output goes to a file, because Python
# doesn't start once the window it would print to is gone.
trap '' HUP INT TERM
TRANSACTION_ACTIVE=0; COMMITTED=1
test_wait commit
trash_approved_files >"$BUILD_STAGE/trash.log" 2>&1 || true
if ! "$CAPABILITY_PYTHON" -B -I -S - "$JOURNAL" >"$BUILD_STAGE/commit.log" 2>&1 <<'PY'
import json, os, shutil, sys
for line in open(sys.argv[1],encoding="utf-8"):
    backup=json.loads(line)["backup"]
    if os.path.isdir(backup) and not os.path.islink(backup): shutil.rmtree(backup)
    elif os.path.lexists(backup): os.unlink(backup)
PY
then
    cat "$BUILD_STAGE/commit.log" >&2
    echo -e "${YELLOW}The new generation is active, but old transaction backups could not be removed. Resolve the reported *.remctl-transaction-backup files before reinstalling.${RESET}" >&2
fi
SERVICE_QUIESCED=0
if [[ ${#TO_TRASH[@]} -gt 0 ]]; then
    if [[ -s "$BUILD_STAGE/trash.log" ]]; then cat "$BUILD_STAGE/trash.log" || true; else echo "Moved the old files to the Trash." || true; fi
fi
# Python's caches and the empty folders a retired pre-2.7.3 install left in the commands folder.
for folder in ${RETIRED_FOLDERS[@]+"${RETIRED_FOLDERS[@]}"}; do
    for module in remctl_runtime remctl_images remctl_serialization remctl_smart_lists remctl_broker remctl_capability_policy remctl_capabilities remctl_mcp remctl_events remctl_workspace remctl_plugin; do
        rm -f -- "$folder/__pycache__/${module}.cpython-"*.pyc 2>/dev/null || true
    done
    rmdir -- "$folder/__pycache__" "$folder/completions" 2>/dev/null || true
done

# The HTTP process imports the client modules once, and launchd reads its file only
# when it loads the service. Reload an already-running endpoint after publishing, or
# it will keep the previous runtime and settings.
if [[ "$CAPABILITY_SIMULATION" != "1" ]]; then
    reload_ok=1
    "$CAPABILITY_PYTHON" -B -I -S - "$CLIENT_DIR" >"$BUILD_STAGE/reload.log" 2>&1 <<'PY' || reload_ok=0
import sys, time
sys.path.insert(0, sys.argv[1])
import remctl_mcp
before = remctl_mcp.http_agent_status()
if before["loaded"]:
    config = remctl_mcp.load_http_config()
    if config is None or not remctl_mcp.reload_http_agent():
        raise SystemExit("Could not reload the active MCP HTTP endpoint.")
    deadline = time.monotonic() + 25
    while time.monotonic() < deadline:
        after = remctl_mcp.http_agent_status()
        if after["running"] and after["pid"] != before["pid"] and remctl_mcp.http_health(config)["ok"]:
            print("Reloaded and verified the active MCP HTTP endpoint.")
            break
        time.sleep(0.25)
    else:
        raise SystemExit("The MCP HTTP endpoint did not become healthy after reloading.")
PY
    cat "$BUILD_STAGE/reload.log"
    if [[ "$reload_ok" != "1" ]]; then
        fail "The new RemCTL generation is installed, but the MCP HTTP endpoint did not reload. Check '$BIN_DIR/remctl mcp status' before using it."
    fi
fi

arm_traps

if [[ "$BOOTSTRAP" == "1" || "$COMPLETION_SHELL" != "none" ]]; then
    setup_shell="$COMPLETION_SHELL"
    [[ "$setup_shell" == "none" ]] && setup_shell="skip"
    if ! PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$BIN_DIR/remctl" setup --shell "$setup_shell"; then
        if [[ "$BOOTSTRAP" == "1" ]]; then fail "RemCTL installed, but first-run bootstrap setup failed."; fi
        echo -e "${YELLOW}First-run setup was skipped.${RESET}"
    fi
fi
if [[ "$COMPLETION_SHELL" != "none" ]]; then
    for name in ${SHORT_NAMES[@]+"${SHORT_NAMES[@]}"}; do
        PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$BIN_DIR/$name" setup --shell "$COMPLETION_SHELL" >/dev/null 2>&1 || true
    done
fi
if [[ "$RUN_DOCTOR" == "1" ]]; then
    PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$BIN_DIR/remctl" doctor || echo -e "${YELLOW}Doctor found setup issues. Resolve the reported checks, then rerun '$BIN_DIR/remctl doctor --for-agent'.${RESET}"
fi

echo ""; echo -e "${GREEN}${BOLD}Done!${RESET} RemCTL v$(PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$BIN_DIR/remctl" --version) installed."
echo -e "${DIM}Capability host: $APP_PATH${RESET}"
if [[ "$APP_CONTRACT" == "0" ]]; then
    echo -e "${DIM}First capability-host install: run '$BIN_DIR/remctl onboard'. It requests Reminders and Automation access and opens the exact-host Full Disk Access guide only if needed.${RESET}"
    echo -e "${DIM}If you change Full Disk Access, add only '$APP_PATH', restart the host with 'launchctl kickstart -k \"gui/\$(id -u)/$AGENT_LABEL\"', then run '$BIN_DIR/remctl doctor' (agents: '$BIN_DIR/remctl doctor --for-agent --json').${RESET}"
else
    if [[ "$MIGRATE_SIGNING" == "1" ]]; then
        echo "Installation complete. Run '$BIN_DIR/remctl onboard' to check permissions after the signing migration."
    else
        echo -e "${DIM}Upgrade/reinstall complete. The signed host identity was preserved, so existing permission grants remain valid.${RESET}"
    fi
    echo -e "${DIM}Run '$BIN_DIR/remctl doctor' (agents: '$BIN_DIR/remctl doctor --for-agent --json'). Run '$BIN_DIR/remctl onboard' only if doctor reports host permission trouble.${RESET}"
fi
echo -e "${DIM}Use '$BIN_DIR/remctl permissions full-disk-access' only to reopen or repair the exact-host Full Disk Access guide.${RESET}"
echo -e "${DIM}Connect AI apps: '$BIN_DIR/remctl onboard' offers it, or run '$BIN_DIR/remctl mcp install' (Claude Code, Codex, Claude Desktop/Cowork, Antigravity) any time.${RESET}"
if [[ "$OLD_BIN_DIR" != "$BIN_DIR" ]]; then
    echo "RemCTL's commands moved from $OLD_BIN_DIR to $BIN_DIR. The old paths still work, so you don't have to change anything."
fi
if [[ "$OLD_LAYOUT_RETIRED" == "1" ]]; then
    echo -e "${YELLOW}RemCTL's files moved out of $OLD_BIN_DIR. Quit and reopen Claude Desktop, Codex, and any Claude Code sessions that were open during this upgrade; until then, RemCTL's reminder cards won't load there.${RESET}"
fi

# Terminal finds remctl only if the commands folder is on PATH, and a new Mac's
# PATH doesn't have ~/.local/bin. Guided setup asks before it edits the login shell's
# profile. The rules are in remctl_runtime.terminal_path, which doctor and
# onboard use too. A checkout uses its own copy, because --release can install
# a RemCTL from before 2.10.5, which has none.
#   terminal_path missing    succeeds if Terminal won't find remctl and a line would fix it
#   terminal_path add        adds that line, unless Terminal already finds remctl
#   terminal_path advice     prints the command to try, which works when typed
terminal_path() {
    "$CAPABILITY_PYTHON" -B -I -S - "$SCRIPT_DIR" "$CLIENT_DIR" "$BIN_DIR" "$1" <<'PY'
import sys
sys.path[:0] = sys.argv[1:3]
import remctl_runtime
folder, action = sys.argv[3:]
path = remctl_runtime.terminal_path(folder)
missing = bool(path.line) and not path.on_path and not path.in_profile
if action == "missing":
    raise SystemExit(0 if missing else 1)
if action == "advice":
    print("\n".join(path.advice()))
elif missing:
    try:
        remctl_runtime.add_to_terminal_path(path)
    except OSError as error:
        raise SystemExit(f"Could not add {path.folder} to PATH: {error}")
    print(f"Added {path.folder} to PATH in {path.profile_name}.")
elif path.on_path:
    print("Terminal already finds remctl.")
elif path.in_profile:
    print(f"{path.profile_name} already lets Terminal find remctl.")
else:
    raise SystemExit(f"Could not add {path.folder} to PATH for this shell; add it yourself.")
PY
}
# RemCTL is installed. From here Ctrl-C answers a question or stops setup, and
# the installer still says how to use RemCTL.
trap : INT
GUIDED=0
if [[ "$BOOTSTRAP" == "1" && "$NON_INTERACTIVE" != "1" && -t 0 && -t 1 ]]; then GUIDED=1; fi
echo ""
if [[ "$GUIDED" == "1" && "$ADD_TO_PATH" != "1" ]] && terminal_path missing; then
    # In a subshell, because bash 3.2 goes on reading after a trapped Ctrl-C.
    answer="$(read -r -p "Add remctl to Terminal's PATH? [Y/n] " && printf '%s' "$REPLY")" || { answer=n; echo; }
    case "$answer" in ""|[Yy]|[Yy][Ee][Ss]) ADD_TO_PATH=1 ;; esac
fi
# RemCTL is installed by now, so a profile that can't be edited is only a warning.
if [[ "$ADD_TO_PATH" == "1" ]]; then terminal_path add || true; fi
if [[ "$GUIDED" == "1" && "$CAPABILITY_SIMULATION" != "1" ]]; then
    echo "Starting guided setup..."
    onboard_result=0
    PYTHONDONTWRITEBYTECODE=1 "$CAPABILITY_PYTHON" "$BIN_DIR/remctl" onboard || onboard_result=$?
    # After Ctrl-C (130), onboard has already said how to use RemCTL and finish setup.
    if [[ "$onboard_result" != "0" && "$onboard_result" != "130" ]]; then
        echo "RemCTL is installed. Finish the reported permission steps, then run '$BIN_DIR/remctl doctor'."
    fi
else
    terminal_path advice
fi
