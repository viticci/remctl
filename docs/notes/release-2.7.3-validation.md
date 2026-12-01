# RemCTL 2.7.3 release validation

RemCTL 2.7.3 moves everything but the three commands out of the commands folder (#86), keeps a custom install where it is when upgrading without a location (#86), and finds project-scoped MCP connections (#87). The release was built from commit `9316ffb`.

## What changed

- `install.sh` publishes the client payload to `PREFIX/Library/Application Support/RemCTL/Client` and only `remctl` (a link into it), `rctl`, and `reminders` to the commands folder. The ownership manifest moves into the client folder as version 2 and records the commands folder. Upgrading a pre-2.7.3 install retires its files from the commands folder inside the same publish journal, so a failure restores them.
- With no `PREFIX`, `REMCTL_BIN_DIR`, or `REMCTL_APP_DIR`, `install.sh` and `uninstall.sh` share one `find_existing_install`: the LaunchAgent, then the client manifest, then the old layout's app marker in `$PREFIX/bin`, `~/.local/bin`, and absolute `PATH` folders. A `PATH` candidate qualifies only by holding this install's link into the client folder or a current-user-owned marker naming the discovered app, and never the client folder itself.
- Folders are compared by identity (`-ef`, and device plus inode in the publish step, with case-folded names), so another spelling of one folder is never treated as a move, and the publish refuses two entries for one file.
- An install record that's gone or unreadable is repaired after a yes in a terminal when the commands folder holds only RemCTL's standard links or no `remctl`. A failure the Trash can't fix stops before anything moves.
- `doctor`'s `PATH` hint names the commands folder, not the client folder.
- `registration_status` reads the `.mcp.json` of each project in `~/.claude.json` (skipping projects whose `disabledMcpjsonServers` or `disabledMcpServers` list names RemCTL) and the `.codex/config.toml` of each trusted Codex project with an absolute path.
- After moving a pre-2.7.3 layout, the installer tells people to quit and reopen AI apps that were open during the upgrade.

## Upgrade checks

- The lifecycle tests install with the shipped 2.7.2 installer into a temporary prefix, upgrade, and check every file. Failures injected early and late in the publish restore the 2.7.2 layout byte for byte with no backups left. Further tests cover a custom commands folder found through `PATH`, other spellings of one folder (trailing slash, link, different case), an unreadable install record with and without the `remctl` link, and uninstalling each layout.
- A 2.7.2 MCP server started from a flat commands folder, then left running while the folder was reduced to the three links, kept answering `tools/list`, `lists`, `doctor`, and prompts, but `resources/read` for the reminders card returned `Internal error`: 2.7.2 reads the card page from its own folder. This led to the restart notice. Later upgrades replace files in place in the client folder, so running servers keep finding them.

## Regression checks

- Full suite on the M5 Ultra after the round 2 fixes: 1,002 tests, OK, 6 skipped.
- Full suite on `9316ffb`, the build commit: 1,002 tests, OK, 6 skipped.

## Review

Gemini 4 Neon (high thinking) and Muse Wonder Full (high reasoning) reviewed the change in three rounds. Round 1 found an uninstall guard that blocked real uninstalls outside `PREFIX`, a link or trailing-slash spelling that deleted the commands, a rolled-back upgrade whose recovery check couldn't find the broker, the `PATH` hint naming the client folder, a dead end after an unreadable install record, and an old custom commands folder that wasn't found. Round 2 found a case-only spelling that still deleted the commands, the record repair failing when `remctl` was missing, the `PATH` scan able to pick the client folder, the uninstaller lacking the same discovery, and malformed disabled-server lists. All were fixed with tests. Round 3 found no Important issues. Accepted limits: a Claude Code project server still waiting for approval counts as connected, and only the first project with a RemCTL server is reported.

## Installed acceptance

This Mac's 2.7.2 install was upgraded from source with its Developer ID identity and existing protected Python, so no administrator password was needed. Afterwards `~/bin` held only `remctl` (a link into the client folder), `rctl`, and `reminders`, and no RemCTL caches. All three commands report 2.7.3. `doctor` reports zero failures and two warnings, both the Capability Host not having verified Automation yet. `remctl mcp status` shows Claude Code and Codex connected through their plugins, Claude Desktop and Cowork connected, and the Tailscale endpoint serving, all as before the upgrade. The installer reloaded and verified the Tailscale endpoint. The installed host's CDHash is `b0a64426318fe78c5b712ac1fe4ce9f08c0df42b`.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated. A quarantined copy of the disk image passes Gatekeeper as Notarized Developer ID, and so do both apps inside it.

| Artifact | Verification value |
| --- | --- |
| App submission | `816ba31f-8566-41e2-9eb9-d20372ae4af4` — Accepted |
| Disk image submission | `79440eb7-b545-48be-ab42-c1b43b9e20af` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `75a815b399002ddea731640a50c870c4a9a29d8cdd4163f598954939106e89e1` |
| Release host CDHash | `e300d91549913718552bf06038ac504faaa12ad9` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `e27e0d8bcdbb16307db2bbb23927944a10af7f4c3096544b8004c48840223a34` |

The runtime ID matches 2.7.2's, so people updating from the 2.7.2 download shouldn't be asked for their administrator password.

## Coverage limits

The disk image's own installer wasn't run on this Mac, because its runtime isn't installed here and that needs an administrator password; the password-free update for 2.7.2 download users follows from the installer's code, not a run. The layout move was run for real only on this Mac's default-location install; custom locations were checked in temporary prefixes. Project-scoped connections were checked with test configs, not a live Claude Code or Codex project.

## Publication

Published on December 1, 2026. The `v2.7.3` tag points to commit `9639ceb`, which adds the release notes and this validation on top of the build commit `9316ffb`; the disk image was built from `9316ffb`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.7.3) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`75a815b399002ddea731640a50c870c4a9a29d8cdd4163f598954939106e89e1`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it.
