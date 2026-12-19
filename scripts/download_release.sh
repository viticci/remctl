#!/bin/bash
# Download the default release; the installer verifies publisher and Gatekeeper.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ARCH="$(uname -m)"
case "$ARCH" in arm64|x86_64) ;; *) echo "Unsupported Mac architecture: $ARCH" >&2; exit 1 ;; esac
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/remctl-download.XXXXXX")"
MOUNT="$STAGE/mounted"
mkdir "$MOUNT"
cleanup() {
    /usr/bin/hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || true
    rm -rf -- "$STAGE" 2>/dev/null || true
}
trap 'download_status=$?; cleanup; exit "$download_status"' EXIT
# install.sh has checked the arguments; --release picks one tag instead of the latest.
RELEASE=""
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
    if [[ "${args[i]}" == "--release" ]]; then RELEASE="${args[i + 1]:-}"; fi
done
[[ -z "$RELEASE" || "$RELEASE" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid release version: $RELEASE" >&2; exit 2; }
if [[ -n "$RELEASE" ]]; then
    URL="https://github.com/viticci/remctl/releases/download/v$RELEASE/RemCTL-$ARCH.dmg"
    echo "Downloading the signed RemCTL $RELEASE release for ${ARCH}..."
else
    URL="https://github.com/viticci/remctl/releases/latest/download/RemCTL-$ARCH.dmg"
    echo "Downloading the signed RemCTL release for ${ARCH}..."
fi
if ! /usr/bin/curl --fail --location --silent --show-error --proto '=https' --tlsv1.2 "$URL" -o "$STAGE/RemCTL.dmg"; then
    if [[ -n "$RELEASE" ]]; then
        echo "RemCTL $RELEASE has no ${ARCH} download. Releases are listed at https://github.com/viticci/remctl/releases." >&2
    else
        echo "No downloadable release was available. To build this checkout for free, run ./install.sh --from-source." >&2
    fi
    exit 1
fi
/usr/bin/hdiutil attach "$STAGE/RemCTL.dmg" -readonly -nobrowse -mountpoint "$MOUNT" -quiet
/bin/bash "$ROOT/install.sh" --prebuilt "$MOUNT/RemCTL Capability Host.app" "$@"
