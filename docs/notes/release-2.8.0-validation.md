# RemCTL 2.8.0 release validation

RemCTL 2.8.0 adds the Raycast extension, fixes busy-host errors, location alarms, two private list colors, and the plain-text store error, and fixes #88, #89, and #90. The release was built from commit `5f14271`.

## What changed

- `raycast/` holds the Raycast extension. It calls the installed `remctl` with `--json` and reads one shared snapshot. The [Raycast doc](../raycast.md) covers how it finds RemCTL and where each Raycast feature goes.
- The Capability Host serves 16 clients at a time. RemCTL now retries a refused connection for up to 30 seconds, also when the refusal arrives while the request is still being sent, and the host's listen backlog is 128.
- Time-alarm edits keep location alarms, gray and teal private list colors go to the helper as hex, and `--json` reads that can't open the Reminders store return `reminders_store_unavailable`.
- `install.sh` guards its empty argument list for bash 3.2 (#88).
- A project-scope MCP install writes `/bin/sh -c 'PATH="$HOME/bin:$HOME/.local/bin:$PATH" exec remctl mcp'`, `remctl mcp config` has `project-json` and `project-toml` formats, and `registration_status` reads `sh -c` commands the way `sh` runs them, and `${HOME}` for Claude Code (#89). RemCTL's folders come before `PATH` because Homebrew's unrelated `remctl` (a Kerberos client) would otherwise start.
- When the host reports `targetNotRunning` for Automation, both `doctor` checks say to open Reminders once (#90).

## Issue checks

- #88: a new test copies `install.sh` into a scratch checkout with a stub downloader and runs it with `/bin/bash` 3.2 and no arguments. It failed with "ORIGINAL_ARGS[@]: unbound variable" before the fix and reaches the download after it.
- #89: the real `claude mcp add --scope project` wrote the portable entry. Launched with `env -i` in simulated home folders that had RemCTL only in `~/bin` or only in `~/.local/bin`, it served MCP. `doctor`'s matcher reported the generated entry and the reporter's Codex form as connected, where 2.7.3 reported both as a different RemCTL path. Single-quoted `'$HOME'` and a bare `~/bin/remctl` command are still reported.
- #90: after this Mac's upgrade restarted the host with Reminders closed, `doctor` showed both warnings with the new advice. After `open -g -a Reminders`, `doctor` reported 0 warnings within about 10 seconds, and it still did after Reminders quit.

## Regression checks

- Full suite on `5f14271`, the build commit: 1,009 tests, OK, 6 skipped.
- The Raycast extension's `npm run lint` and `npm run build` pass. The UI bundle's tests and type check pass.

## Review

GPT-6.2 Sol (high reasoning) reviewed the #88–#90 fixes in two rounds. Round 1 found that an entry written from a `~/.local/bin` install broke for people using `~/bin`, and that `doctor` accepted single-quoted `'$HOME'` and a bare `~/bin/remctl` command. All three were fixed with tests. Round 2 confirmed those fixes, found a docs wording issue that was fixed, and raised one more: the entry prefers RemCTL's folders over a source checkout earlier on `PATH`. That order was kept on purpose, because putting `PATH` first would start Homebrew's `remctl` for anyone who has it, and the [MCP doc](../mcp.md) explains it.

## Installed acceptance

This Mac's 2.7.3 install was upgraded from source with its Developer ID identity and existing protected Python, so no administrator password was needed. All three commands report 2.8.0. `doctor` reports 17 checks and 0 failures; the two Automation warnings cleared after Reminders was opened, as described for #90. `remctl mcp status` shows Claude Code and Codex connected through their plugins, Claude Desktop and Cowork connected, and the Tailscale endpoint serving. The installed MCP server reports 2.8.0, lists 21 tools, and answers `lists`. `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header that `build_distribution.py` writes at install time; that's been true since before 2.7.3. The installed host's CDHash is `78580e5d802bcaffa6fd1bcbbcf31d600df27142`.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated. A quarantined copy of the disk image passes Gatekeeper as Notarized Developer ID, and so do both apps inside it. The disk image's host reports 2.8.0.

| Artifact | Verification value |
| --- | --- |
| App submission | `baf1f8df-4681-4eb7-b157-98f25b8d0d49` — Accepted |
| Disk image submission | `2197a5bc-e1e5-476c-b2c0-b8df6f7de0f2` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `d11231e236ec97416a566ad2383510a1864588002a2c2beac3f124533b6887b0` |
| Release host CDHash | `f3dd30d435579f98af1b832d97a8f528a78fa2c3` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `e27e0d8bcdbb16307db2bbb23927944a10af7f4c3096544b8004c48840223a34` |

The runtime ID matches 2.7.2's and 2.7.3's, so people updating from either download shouldn't be asked for their administrator password.

## Coverage limits

The disk image's own installer wasn't run on this Mac, for the same reason as 2.7.3: its runtime isn't installed here, and installing it needs an administrator password. Claude Code didn't connect live to a project server, because it waits for a one-time approval of each project's servers. The #90 fix was seen only on this Mac. The Raycast extension wasn't in the Store yet at release time.

## Publication

Published on December 2, 2026. The `v2.8.0` tag points to commit `95baade`, which adds the release notes and this validation on top of the build commit `5f14271`; the disk image was built from `5f14271`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.8.0) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`d11231e236ec97416a566ad2383510a1864588002a2c2beac3f124533b6887b0`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it.
