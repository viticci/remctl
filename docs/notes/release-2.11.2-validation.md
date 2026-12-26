# RemCTL 2.11.2 release validation

RemCTL 2.11.2 fixes six bugs from a code audit and removes repeated and unused code. It was built from commit `4efd2b1` and published on December 26, 2026.

## What changed

- **Completed reminders** (`remctl_workspace.py`, Raycast). A new `sort: "completed"` orders by completion date before the page is cut. Raycast's completed view and its AI tool ask for it. Other views keep their order.
- **More than 10,000 active reminders** (Raycast). The extension reads every page, and stops with an error if a page repeats.
- **Smart List editor** (Codex plugin). A filter with only excluded tags opens and keeps its tags. A filter the visual editor can't show opens as JSON.
- **Codex settings.** `mcp status` and `mcp install` find a `remctl` server whichever way its TOML header is written, and `mcp config` escapes emoji correctly.
- **Workspace paging.** A page size of zero is an error.
- **Cleanup.** 928 fewer lines: 777 of test setup and 151 of source and styles.

## Regression checks

- Each bug has a test that failed on 2.11.1's code.
- Full suite on `4efd2b1`, split into parallel processes: 1,054 tests, 7 skipped, 3 failures, all explained. One passed a 3-second limit on a busy Mac and passes alone. One failed because the suite was started with `nohup`, and passes without it. `test_session_limit_and_expiry` fails on any Mac that has been up for less than an hour, on 2.11.1's code too, and passes after that.
- The shared test setup makes the same calls and assertions as before, and no test case was lost.
- Help text, MCP tool lists, and schemas (21 and 70 tools) are the same as 2.11.1's, apart from the version and the workspace page's address.
- Loading a real library of 65 active and 2,293 completed reminders in Raycast's code isn't slower: 1.1 to 1.3 seconds, against 0.7 to 4.2 before.

## Review

GPT-6.1 Sol reviewed `4efd2b1` and found nothing wrong.

## A test that changed real settings

An early draft of the new Codex test turned off the TOML parser and ran the real `codex mcp add`. That added a `remctl` server with a made-up path to the settings of the Mac it ran on, and hid the plugin's tools from new Codex sessions there for about 40 minutes. The entry was removed. The version in `4efd2b1` could do the same on Python 3.10, so `76f177e` keeps the test away from the `codex` command. Tests aren't part of the disk image.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and a quarantined copy passes Gatekeeper.

| Artifact | 2.11.2 |
| --- | --- |
| App submission | `28953f1e-9189-46db-9d80-aa843f798c20` |
| Disk image submission | `e00f92a4-0160-40c9-adcd-a95428bfae71` |
| `RemCTL-arm64.dmg` SHA-256 | `9da022301382e9243b491dac9dfd2bd9bde1156d68b2d88c27860d29ebbd84a1` |
| Release host CDHash | `412163a19802e8ee868033c04c6174baa2370e70` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`, so updating from 2.10.1 or later doesn't ask for an administrator password. A first build had a new ID, because the certificate was named by its hash instead of its name. It was discarded.

From the disk image, in empty home folders: the four Ctrl-C checks, six PATH checks, the locked commands folder, and the Codex settings checks pass.

## Installed acceptance

- **M5 Ultra (macOS 27.2.1)** was updated from the disk image itself. Three earlier attempts used a mounted copy marked as a browser download. macOS then asked "Are you sure you want to open it?" about the Capability Host and held it. The installer gave up after about 30 seconds and put 2.11.1 back. From the unmarked file it took 13 seconds.
- **PROLED** runs a source build signed with a local certificate, so it was updated from source at `4efd2b1` to keep its permissions. The disk image has the same checksum there, passes Gatekeeper, and passes the Codex settings checks.
- On both, `doctor` has 0 failures, fifteen real reads are identical before and after, the completed page now starts with the newest, and a new MCP session answers 2.11.2 with 21 tools. Settings, connections, shell profiles, and permissions are unchanged. On the M5 Ultra, new Claude Code and Codex sessions read lists, and the tailnet endpoint returns 401 without its token and 2.11.2 with it.

## Coverage limits

The Raycast fixes ran in tests and against a real library, not in Raycast's window. The Smart List editor ran in Chrome, not inside Codex. **Install RemCTL** wasn't double-clicked. Whether it leads to the same macOS question after a browser download wasn't tested. Antigravity's `agy` wasn't run.

## Publication

The `v2.11.2` tag points to the build commit `4efd2b1`; `76f177e` and these notes came after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.11.2) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL and is byte-for-byte the installed one.
