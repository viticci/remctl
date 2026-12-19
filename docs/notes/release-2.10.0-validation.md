# RemCTL 2.10.0 release validation

RemCTL 2.10.0 has a new icon, a smaller tool catalog for Codex, workspace links and page tools in the Codex plugin, MCP commands that match RemCTL's sibling apps, and unattended installer updates. The release was built from commit `7dedf68`.

## What changed

- **Icon.** `assets/RemCTL.icon`, `assets/remctl.icns`, the MCP and permissions PNGs, the new 128 px `remctl-context-icon.png` for the Codex workspace, and both plugin and Raycast icons now use the pixel icon. The `.icns` has every size up to 1024 px.
- **Icons in `initialize`.** `serverInfo.icons` is sent only when the client asks for protocol `2025-11-25`. MCP SDK 1.18.2 rejects the field in older revisions and then lists no tools.
- **Codex tool size.** Codex hides an Agent Plugin's tools once one passes 8,000 bytes or all such plugins together pass 64,000 bytes, and drops every parameter description from a tool whose schema passes 5,000 bytes (`codex-rs/tools/src/json_schema/compaction.rs`). In plugin mode the server instructions are one sentence that points to the reminders skill, because Codex copies them into every tool. The longest descriptions are shorter, and `update_reminder`'s description lists what needs `private`, since its schema is about 5,500 bytes and loses its parameter descriptions. By Codex's count the 21 standard tools now take 21,929 bytes; a test keeps them under 28,500 by its own, higher count.
- **Workspace links ([#93](https://github.com/viticci/remctl/issues/93)).** The reminders skill tells Codex to reply with `codex://plugins/remctl@remctl-local/app/open_workspace?path=…` links instead of opening tabs it can't close. A link switches an open workspace, also when the workspace wasn't open yet. Lists, smart lists, and the built-in views have paths; reminders already did.
- **Page tools and comments.** An open workspace registers four WebMCP tools (`current_view`, `show_view`, `set_layout`, `select_reminders`) that change only the view. Reminder text they return is marked as untrusted. **Comment…** uses Codex's annotations. `@openai/mcp-extensions` is 0.3.0.
- **MCP commands.** `remctl mcp install` and `uninstall` take app names as arguments; `--client` and `remove` still work. Launchers and configs run `remctl mcp serve`. Plain `remctl mcp` serves when stdin isn't a terminal, so configs written by earlier versions keep working, and shows status in Terminal. The Tailscale LaunchAgent runs `remctl mcp serve --http`. App names are checked in `cmd_mcp` rather than by argparse `choices`, which Python 3.10 and 3.11 apply to an empty argument list.
- **Installer ([#94](https://github.com/viticci/remctl/issues/94)).** `--non-interactive` never prompts or runs `sudo` and exits 77, before changing anything, when the release's protected Python is new to the Mac. `--dry-run` reports whether a password would be needed. `--release X.Y.Z` downloads that release, and with `--prebuilt` it checks the app's version. A downloaded disk image is no longer moved to the Trash.

## Regression checks

- `tests/test_mcp_server.py` covers icons by protocol version, app names for `install` and `uninstall` including an unknown name, legacy `remctl mcp` configs, and the uninstall report. `tests/test_desktop_plugin.py` covers the plugin's instructions, tool sizes, and links.
- `remctl mcp install`, `install codex`, `uninstall`, and an unknown name parse correctly under Python 3.11.
- MCP SDK 1.18.2 and 1.26.0 both list 21 tools from `remctl mcp serve` and from plain `remctl mcp`.
- Dry runs of `--non-interactive`: updating from 2.9.0 exits 0, and from 2.8.0, whose runtime differs, exits 77. Neither leaves files in the Trash or a mounted image.
- Full suite on `7dedf68`: 1,029 tests, OK, 7 skipped.

## Review

A fresh Claude reviewer checked the 2.10.0 delta (`b02e35e`) in one round and found one important bug: under Python 3.10 and 3.11, a bare `remctl mcp install` failed, because argparse checked the empty list against `choices`. It also found two pre-existing uninstall bugs (`mcp uninstall tailscale` raised `KeyError`, and results said "connected"), a fish completion gap, a stale sentence in `docs/mcp.md`, the missing `/urgent` link in the skill, and Raycast Store screenshots that still showed the old icon. `7dedf68` fixes all of them. The screenshots were patched by replacing the icon, not retaken.

## Installed acceptance

This Mac's install was upgraded with `./install.sh --prebuilt` and the notarized app, run as an unattended job: `--non-interactive --release 2.10.0 --doctor` with no terminal. A dry run first reported that no password was needed; the install then finished with exit 0, without a prompt or an administrator password. This was the first real run of `--non-interactive`. `remctl --version` and the host report 2.10.0, the installed host's CDHash matches the release, and `doctor` reports 17 checks, 0 warnings, 0 failures.

MCP SDK 1.18.2 and 1.26.0 both list 21 tools from the installed `remctl mcp serve`, from plain `remctl mcp`, and from the launcher in the older Claude Code plugin, which still runs `remctl mcp`. An `initialize` for 2025-06-18 gets no icons, and one for 2025-11-25 does. The plugin server lists 70 tools and sends the one-sentence instructions. The Codex plugin was refreshed to 2.10.0. `scripts/verify_installed_surfaces.py` matches every installed file, including the Codex plugin cache, except `remctl`, whose only difference is the launcher header that `build_distribution.py` writes. It skips the Claude Code plugin cache, because this Mac's Claude Code still has the 2.7.2 plugin.

PROLED was updated from source to 2.10.0, and its `doctor` reports 17 checks, 0 warnings, 0 failures. Its Codex plugin was refreshed to 2.10.0, and a 2025-06-18 `initialize` there gets no icons.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `5a1c5be9-d63c-4c87-904b-6e30125ab28c` — Accepted |
| Disk image submission | `933e9e89-7d6f-4b88-9daa-07a57a199927` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `c5fe9be32ea1775dcf2b225acbdf565c9ac836aac71608497816f7c44abd1cca` |
| Release host CDHash | `faa9f48eb34ada8dc6d042837ecfd205e055980c` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.9.0's, so updating from 2.9.0 doesn't ask for an administrator password.

## Coverage limits

The disk image's own installer wasn't run; the same notarized app was installed with `--prebuilt`. PROLED was updated from source, not from the release.

## Publication

Published on December 19, 2026. The `v2.10.0` tag points to commit `3d38025`, which adds the release notes and this validation on top of the build commit `7dedf68`; the disk image was built from `7dedf68`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.0) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`c5fe9be32ea1775dcf2b225acbdf565c9ac836aac71608497816f7c44abd1cca`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it. Issues #93 and #94 were closed with links to the release.

The Raycast Store update (new icon, screenshots, and changelog) is [raycast/extensions#35550](https://github.com/raycast/extensions/pull/35550), waiting for Raycast's review.
