# RemCTL 2.10.3 release validation

RemCTL 2.10.3 updates the Full Disk Access guidance for macOS 27.3, after a report that a 'Choose Folders' grant left the host unable to read the Reminders store (#97). The release was built from commit `322dd56`.

## What changed

- **Choose Folders (#97).** macOS 27.3 can offer 'Choose Folders' instead of Full Disk Access. A new `CHOOSE_FOLDERS_NOTE` says to pick 'Bypass System Protections' instead. It appears in the hosted store error (`reminders_store_access_error` inside the host), the host's Full Disk Access fix (`capability_host_full_disk_access_fix`), the printed guidance, and the helper window's subtitle. Direct mode doesn't show it, because direct callers manage their own access.
- **The settings link.** On macOS 27.3, the `Privacy_AllFiles` link lands on Privacy & Security, one level above Full Disk Access. The printed guidance and the helper no longer say they opened Full Disk Access; they say they opened Privacy & Security and ask you to click Full Disk Access if it isn't open.
- **doctor.** When the host runs but reports Full Disk Access refused, the `capability_host` and `database` checks now use the host's own fix, which names the app and carries the note. Before, the first said to run `remctl onboard` and the second said the host was unavailable.
- **Docs.** The README explains [why 'Choose Folders' doesn't work](../../README.md#why-choose-folders-doesnt-work). The installation guide points there and mentions the settings link.

## Why Choose Folders can't work

On a Mac running macOS 27.3:
- The sandbox's own storage-class query puts `~/Library/Group Containers/group.com.apple.reminders` in the App Data class (`kTCCServiceSystemPolicyAppData`), the same class as Calendar's container.
- 'Choose Folders' grants private folders (`kTCCServiceSystemPolicyPrivateFolders`). Mail's, Messages', Safari's, and Notes' folders are in that class.
- When a process reads the Reminders store, `sandboxd` checks `kTCCServiceSystemPolicyAppDataDetailed` with user interaction not allowed, so there is no prompt.

A throwaway signed test app with no grant was refused with EPERM everywhere: in its own process, and in its Python, `sqlite3`, and `ls` child processes. `access()` agreed with `open()`, and the `-wal` and `-shm` files got the same answer as the database. A real 'Choose Folders' grant wasn't tested: it needs an administrator's password, and Federico chose to skip it. The reporter's own attempt, a grant that System Settings accepted, still left the host denied.

## Regression checks

- `test_store_access_error_names_host_only_inside_sealed_child`, `test_print_full_disk_access_guidance_copies_only_signed_host_path`, and `test_launch_full_disk_access_helper_passes_targets_and_after_commands` gained assertions for the note, its absence in direct mode, and the new settings wording. All failed before the change.
- `test_doctor_tells_a_host_without_full_disk_access_to_skip_choose_folders` runs `gather_doctor_checks` with a running host whose Full Disk Access is denied. Before the fix, neither check named the host or the note, and `database` said the host was unavailable.
- Full suite on `322dd56`: 1,034 tests, OK, 7 skipped. The UI tests and `tsc` pass.

## Review

A GPT-6.1 Sol reviewer read the guidance change (`e9cb0be`). It found nothing important: the note stays out of direct mode, nothing depends on the old strings, and the subtitle fits in two lines. Its one nit was that `remctl doctor`, the command the reporter ran, didn't show the note. `322dd56` fixed that and the misleading "unavailable" text. The fix wasn't re-reviewed; the new test covers it.

## Installed acceptance

On the M5 Ultra (macOS 27.2.1), 2.10.2 was upgraded with `./install.sh --non-interactive --release 2.10.3 --doctor`, which downloads the public release. A dry run first said no password was needed, and the install exited 0 with no prompt.

- With Reminders closed, the installer's `doctor` run said `Capability Host: ready; Automation not verified`. After Reminders was opened in the background, `doctor` printed `Capability Host: full ready` and reported 17 checks, 0 warnings, 0 failures.
- The host's CDHash is `45e32e54b7d409290ea7e73436d6767fee292262`. Its Full Disk Access, Reminders, Automation, and Contacts grants are still authorized. No `*.remctl-transaction-backup` files were left.
- Over raw JSON-RPC, `remctl mcp serve` answers 2.10.3 with 21 tools, a ready `doctor`, and a `lists` read. The Claude Code plugin's launcher gives the same result, and the Codex plugin's launcher lists 70 tools in plugin mode.
- The Tailscale endpoint returns 401 without its bearer token, and 2.10.3 with 21 tools and a `lists` read with it.
- The Codex plugin was refreshed to 2.10.3 (build `b551795b27474cfe`). The Claude Code plugin was updated to 2.10.3 in all ten Claude Code profiles on the M5, plus `claude_quaternary`'s project scope.
- `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header.

PROLED (macOS 27.3) runs a source build signed with a local development certificate, so it was updated from source at `v2.10.3` with `--non-interactive`, from 2.10.1. A dry run said no password was needed; the install exited 0 without one. `doctor` reports `full ready`, 17 checks, 0 warnings, 0 failures. Its Full Disk Access, Reminders, and Automation grants are unchanged, and Contacts is still not requested. Its host CDHash is `9d0ba20912a43573b9ca890cb6ce78e21a1744ac`. Its server answers 2.10.3 with 21 tools, a ready `doctor`, and a `lists` read, also through Claude Code's configured command; plugin mode lists 70 tools. Its Codex plugin was refreshed to 2.10.3. From PROLED, the M5's Tailscale endpoint returns 2.10.3 with the token and 401 without it.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `8763f092-f8e6-4571-a18e-7cd5a8c84d73` — Accepted |
| Disk image submission | `035e0aca-f270-4abe-9aad-f8393d691c04` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `65b632d71bb0bb4253a8145d17fe3decc553ec23cef82cb940c231705392ca65` |
| Release host CDHash | `45e32e54b7d409290ea7e73436d6767fee292262` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.10.2's and 2.10.1's, so updating from either doesn't ask for an administrator password.

## Coverage limits

A real 'Choose Folders' grant was never tested, so whether one would let the host process itself read the store is unproven. RemCTL's Python reader is refused either way, per the reporter's result. The helper window's new wording was checked in tests and by measuring the subtitle, not by opening the helper on macOS 27.3. The disk image's own installer wasn't run; the M5 installed the same disk image through the checkout's `--release` download.

## Publication

Published on December 21, 2026. The `v2.10.3` tag points to the build commit `322dd56`; these notes were added after it. The repository has no GitHub Actions workflows, so the commit has no checks; the gate was the full suite above. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.3) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`65b632d71bb0bb4253a8145d17fe3decc553ec23cef82cb940c231705392ca65`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. Issue #97 was closed as not planned, with a comment that explains why and links the README section and this release.
