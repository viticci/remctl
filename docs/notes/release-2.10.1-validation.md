# RemCTL 2.10.1 release validation

RemCTL 2.10.1 fixes an update that stopped halfway when the Terminal window closed, and tells people how to clear what such an update left behind. The release was built from commit `5ef0910`.

## What changed

- **Closing the window.** Closing Terminal sends the installer a hang-up signal (HUP). `install.sh` trapped `EXIT`, `INT`, and `TERM` but not `HUP`, and macOS's bash 3.2 then runs the `EXIT` trap at once with status 0, so `cleanup` saw success and skipped the rollback. The previous app, LaunchAgent, `remctl`, `rctl`, and `reminders` stayed as `*.remctl-transaction-backup` files, and every later install and uninstall refused to run. `install.sh` now has `trap 'exec >/dev/null 2>&1; exit 129' HUP`: the redirect is needed because Python won't start writing to a terminal that's gone. `cleanup` ignores a second HUP while it rolls back.
- **Recovery command.** When leftover backups block an install or uninstall, `install.sh` and `uninstall.sh` print one `find … -exec mv -f {} ~/.Trash/ \;` command over the folders that install uses and that exist, quoted with `printf %q`. The uninstaller also covers the recorded commands folder and the original and legacy LaunchAgent folders. Before, the uninstaller told people to rerun `install.sh`, which then refused too.
- **Test pause.** `REMCTL_TEST_HOST_WAIT=1` pauses where a real install waits for the host, only in the temporary-prefix simulation. The waiting process prints the marker itself, so a test can't close the window before the pause starts.
- `scripts/download_release.sh` needs no change: it runs the checkout's `install.sh`, which now has the trap.

## Regression checks

- `test_closing_the_terminal_window_mid_upgrade_restores_the_previous_install` runs an upgrade in a real pseudo-terminal owned by another process, as Terminal owns its window, and closes it during the host wait. It checks that no backups are left, that the previous app, LaunchAgent, `remctl`, `rctl`, and `reminders` are back with their original inodes, and that the next install succeeds. Without the fix it fails with 32 backups left; with it, it passes.
- `test_stale_backup_error_prints_a_command_that_clears_every_leftover` plants backups in the commands folder, the client folder, its completions folder, Applications, and LaunchAgents, runs the printed line in `zsh -f` with a temporary home, and checks that all five reach that Trash and the next install succeeds.
- Full suite on `5ef0910`: 1,031 tests, OK, 7 skipped. The UI tests, `tsc`, and `bash -n` on both scripts pass.

## Review and VM acceptance

The coordinator thread reviewed the first version. Its recovery message named four folders, which in a VM left 3 of 33 backups in the completions folder, so the installer still stopped. The `find` command replaced it.

In a disposable macOS 26.5.2 VM with the notarized 2.10.1 disk image: closing Terminal during "Starting and verifying capability host…" restored 2.10.0 (host CDHash `faa9f48e`) within a second, with `rctl` and `reminders` working and no backups left. A normal upgrade then installed 2.10.1 (`49887a1e`). With leftovers present, the installer printed the command, and running it as printed cleared them and let the next install finish.

## Installed acceptance

On the M5 Ultra (macOS 27.2.1), 2.10.0 was upgraded with `./install.sh --non-interactive --release 2.10.1 --doctor` from the checkout, which downloads the public release. A dry run first said no password was needed; the install exited 0 with no prompt. The host's CDHash is `49887a1e764efc6be147da97f3691bd902c02bee`, its Full Disk Access, Reminders, Automation, and Contacts grants are still authorized, and `doctor` reports 17 checks, 0 warnings, 0 failures. MCP SDK 1.18.2 and 1.26.0 both get 2.10.1, 21 tools, a ready `doctor`, and a `lists` read from `remctl mcp serve`, from the Claude Code plugin's launcher, and from the Tailscale endpoint with its bearer token. Plugin mode lists 70 tools. The Codex plugin was refreshed to 2.10.1, and the Claude Code plugin to 2.10.1 in all nine Claude Code profiles. `scripts/verify_installed_surfaces.py` matches every installed file, including both plugin caches, except `remctl`, whose only difference is the launcher header.

PROLED (macOS 27.3) runs a source build signed with a local development certificate, so it was updated from source at `v2.10.1`, with `--non-interactive`, instead of from the disk image: the release's Developer ID signature would have needed its permissions granted again. The install exited 0 without a password. `doctor` reports 17 checks, 0 warnings, 0 failures; its Full Disk Access, Reminders, and Automation grants are unchanged, and Contacts is still not requested, as before. Its host CDHash is `64d35bf15667df78db1e5878e162cb4a1f875f2b`. The installed server answers with 2.10.1, 21 tools, a ready `doctor`, and a `lists` read, also through Claude Code's configured command; plugin mode lists 70 tools. Its Codex plugin was refreshed to 2.10.1. From PROLED, the M5's Tailscale endpoint returns 2.10.1 with the token and 401 without it.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `5b4fa861-ef34-4b54-a7e8-9398be4f3f02` — Accepted |
| Disk image submission | `4ecefa73-1043-413c-b683-b614e23de522` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `9b0062dee6c295d8a219e29221f150a66d57ec1a04dd9328ab39a90353d12e5f` |
| Release host CDHash | `49887a1e764efc6be147da97f3691bd902c02bee` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.10.0's and 2.9.0's, so updating from either doesn't ask for an administrator password.

## Coverage limits

A second hang-up signal during the rollback wasn't tested. The disk image's own installer ran only in the VM; the M5 installed the same disk image through the checkout's `--release` download. The recovery command can leave the app's backup behind when the Trash already holds a folder with the same name; that needs two interrupted 2.10.0 updates, and 2.10.1 rolls back on its own.

## Publication

Published on December 20, 2026. The `v2.10.1` tag points to the build commit `5ef0910`; these notes were added after it. The repository has no GitHub Actions workflows, so the commit has no checks; the gate was the full suite above. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.1) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`9b0062dee6c295d8a219e29221f150a66d57ec1a04dd9328ab39a90353d12e5f`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID.
