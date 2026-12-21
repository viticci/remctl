# RemCTL 2.10.4 release validation

RemCTL 2.10.4 fixes two bugs from an independent audit of 2.10.3, and two older ones found while reviewing those fixes. The release was built from commit `baa62d1`.

## What changed

- **Blank titles.** The bridge refuses an empty title, and `cmd_add` treated that like any other bridge failure and fell back to AppleScript, which created a blank reminder and then timed out. `add` now refuses an empty or blank title before anything is sent (`blank_title`, exit 1), so MCP `create_reminder` does too. `edit --title` refuses a title of only spaces. `edit --title ""` still reports "Nothing to update" and writes nothing.
- **`remctl help`** prints the `--help` text and exits 0.
- **`show` and `export` limits.** `q_reminders` and `q_reminders_for_lists` stopped at 500 rows by default, silently. With `--completed`, the rows left out could be active reminders. Both limits are gone, as is `export`'s at 10,000.
- **All-day import.** An export writes an all-day date as midnight plus `allDay: true`. `import` ignored `allDay`, so the reminder came back due at midnight. It now passes a date-only value.
- **Docs.** `release-2.0.3-validation.md` no longer names a Tailscale address.

## Regression checks

- Four new tests in `test_cli.py`, each failing on the old code: `test_blank_title_is_refused_before_anything_reaches_reminders`, `test_help_command_prints_the_same_text_as_the_help_flag`, `test_import_keeps_an_exported_all_day_reminder_all_day`, and `test_showing_a_long_list_or_group_returns_every_reminder`.
- Full suite on `baa62d1`, split into parallel processes: 1,038 tests, 7 skipped. One failed: `test_sigterm_cancels_an_active_native_permission_request` waited 10 seconds for a test prompt while the Mac's load was about 50. The host and that test are unchanged since 2.10.3. Its module then passed on `baa62d1` and `v2.10.3`, run side by side. The UI tests and `tsc` pass.

## Review

GPT-6.3 Astra read the blank-title and `help` change (`0a86b71`) and found nothing wrong with it. It reported three older problems, each reproduced or checked before deciding:

| Finding | Decision |
| --- | --- |
| Import turns all-day reminders into timed ones | Fixed. Reproduced with a real export and import. |
| Import accepts a relative alarm with no due date, then fails on that item | Not changed. It takes a hand-written file, because exports don't contain `alarm`, and the result names the item and the reason. |
| `show` stops at 500 reminders and `export` at 10,000 | Fixed. On two real lists, `show --completed` hid 3 of 3 and 11 of 15 active reminders. |

The two fixes that came out of the review were not re-reviewed.

## Installed acceptance

On the M5 Ultra (macOS 27.2.1), 2.10.3 was upgraded with `./install.sh --non-interactive --release 2.10.4 --doctor`, which downloads the public release. It exited 0 with no password prompt.

- `doctor` reports `full ready`, 17 checks, 0 warnings, 0 failures. Full Disk Access, Reminders, Automation, and Contacts are still authorized. The host's CDHash is the published one.
- Blank titles are refused by `add`, `edit`, and MCP `create_reminder`. `help` matches `--help`. An exported all-day reminder came back all-day. The two long lists return 866 and 625 reminders with `--completed`, with no active reminder missing.
- The Codex plugin and the Claude Code plugin (ten profiles, plus one project scope) are on 2.10.4. The Tailscale endpoint returns 401 without its token, and 2.10.4 with 21 tools and a `lists` read with it.
- `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header.

PROLED (macOS 27.3) runs a source build signed with a local development certificate, so it was updated from source at `v2.10.4` to keep its grants, with no password. `doctor` reports `full ready`, 17 checks, 0 warnings, 0 failures. Full Disk Access, Reminders, and Automation are unchanged, and Contacts is still not requested. Its host CDHash is `4d89b7172940dd8a4c819ac7e3ecc805f6903ccb`. A `lists` read works, a blank title is refused, and Claude Code's configured command answers 2.10.4 with 21 tools. Its Codex plugin was refreshed.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `6ca193c0-1e52-4993-802a-ab51288c8208` — Accepted |
| Disk image submission | `359f30a3-60c4-4cff-b810-5cd0d539bb22` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `5bb6b34bc7af263afb608b3aa6bba7f587b397ec8e40b53c82aae59b95be2015` |
| Release host CDHash | `059eb61e657aebeaf6d1430b2adcb126d22e9ffe` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.10.3's, 2.10.2's, and 2.10.1's, so updating from any of them doesn't ask for an administrator password.

## Coverage limits

The disk image's own installer wasn't run; the M5 installed the same disk image through the checkout's `--release` download. `show` on a group with more than 500 reminders is covered by the test only.

## Publication

Published on December 21, 2026. The `v2.10.4` tag points to the build commit `baa62d1`; these notes were added after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.4) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID.
