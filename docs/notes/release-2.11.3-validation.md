# RemCTL 2.11.3 release validation

RemCTL 2.11.3 fixes the installation of a browser download on macOS 27, and three smaller problems. It was built from commit `9f4d7f3` and published on December 26, 2026.

## What changed

- **Browser downloads.** After the signature and Gatekeeper checks pass on the installer's private copy, `install.sh` removes the download mark (`com.apple.quarantine`) from it. The installed app has no mark, so macOS doesn't stop the background host.
- **Completed reminders.** `remctl workspace` puts the newest completed reminders first when a request names no order and no list. The Codex plugin's page shows that order as "Newest first". The Raycast extension already in the Store gets the same order.
- **Hermes settings.** `remctl mcp config --format hermes` keeps emoji in a folder's name.
- **A test** no longer fails on a Mac that has been up for less than an hour.

## The macOS 27 question

Tested with real Safari downloads in disposable virtual Macs with Gatekeeper on, by double-clicking **Install RemCTL**.

| | macOS 26.5.2 | macOS 27.3.1 |
| --- | --- | --- |
| New install of 2.11.2 | One question | A second question, about "RemCTL Capability Host". Unanswered: fails after about 30 seconds and nothing is installed. A late answer doesn't count. Answered quickly on a second try: works. |
| 2.11.1 to 2.11.2 | One question | The same second question. Unanswered: fails, and 2.11.1 comes back with every file identical and running. |
| New install of 2.11.3 | Not run | One question. Works, and no installed file has the mark. |
| 2.11.1 to 2.11.3 | Not run | One question. Works, and no installed file has the mark. |

System Integrity Protection was off in the macOS 26 virtual Mac and on in the macOS 27 one. A new install also asks for the Mac's password, in Terminal. That is expected.

## Regression checks

- Full suite on `4ab347c`: 1,055 tests, 10 skipped, no failures. `9f4d7f3` only changes the changelog and release notes. The whole run had `HOME`, `CODEX_HOME`, and `CLAUDE_CONFIG_DIR` in a temporary folder, and the real settings were identical before and after.
- The new tests fail on 2.11.2's code. Without the fix, the install test stopped on macOS's own notice on the Mac it ran on.
- Help text and MCP tool lists (21 and 70 tools) are the same as 2.11.2's, apart from the version, the workspace page's address, and `completed` as a sort order in the plugin's query tool.
- The Codex page's sort menu was checked in Chrome with made-up reminders.

## Review

GPT-6.1 Sol reviewed `37f3ff5..4ab347c` and `76f177e` and found nothing important. It noted that `test_codex_server_is_found_however_its_table_is_written` fails on Python 3.10, which has no TOML parser. 2.11.2 has the same problem.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated.

| Artifact | 2.11.3 |
| --- | --- |
| App submission | `3938fe69-166b-4be5-886c-1c62c0d29823` |
| Disk image submission | `2094a23e-bc20-461a-9c6b-a0f4901d6b85` |
| `RemCTL-arm64.dmg` SHA-256 | `050aef89b792ed82cca623131c5912f8386f82b86f37ab17728333da3fac4bc8` |
| Release host CDHash | `f21a3c5f02e89b803eeb3c83ff0815ff915664f5` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`, so updating from 2.10.1 or later doesn't ask for an administrator password.

From the disk image, in empty home folders: the four Ctrl-C checks and six PATH checks pass.

## Installed acceptance

- **M5 Ultra (macOS 27.2.1)** was updated from the disk image itself, unmarked. The new version was installed and ready, but the installer ended with an error because the Tailscale service hadn't started yet. The Mac's load was about 155. The service came up by itself within three minutes.
- **PROLED** runs a source build signed with a local certificate, so it was updated from source at `9f4d7f3` to keep its permissions.
- On both, `doctor` has 17 checks and no failures, a new MCP session answers 2.11.3 with 21 tools (70 for the plugin) and reads the lists, and completed reminders start with the newest when no order is requested. Settings, including `~/.codex/config.toml`, connections, shell profiles, and permissions are unchanged. On the M5 Ultra, new Claude Code and Codex sessions see 2.11.3, and the tailnet endpoint returns 401 without its token and 2.11.3 with it.

## Known limit

The service for other devices (`net.macstories.remctl.mcp-http`) runs with `ProcessType: Background`, so macOS gives it and the reads it starts very little processor time on a busy Mac. At loads of 169 and 229, `lists` over Tailscale reached RemCTL's 45-second limit. At loads of 66 to 75 it takes 1 to 5 seconds. The setting dates from September 16, 2026.

## Coverage limits

The Codex page's menu was checked in Chrome, not inside Codex. In the macOS 27 virtual Mac, the guided setup was opened but its permissions weren't granted, so no reminders were read there. The 2.11.3 disk image wasn't installed on macOS 26. Antigravity's `agy` wasn't run.

## Publication

The `v2.11.3` tag points to the build commit `9f4d7f3`; these notes came after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.11.3) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL and is byte-for-byte the installed one.
