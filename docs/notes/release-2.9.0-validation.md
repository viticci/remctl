# RemCTL 2.9.0 release validation

RemCTL 2.9.0 adds links to lists: `deepLink` and `infoLink` on every list in JSON and MCP results, and the `list-link` command. The release was built from commit `c5bd903`.

## What changed

- `list_links()` in `remctl` builds both links from the list's `objectUUID`: `x-apple-reminderkit://REMCDList/UUID/contents` (`deepLink`) and `…/details` (`infoLink`). It feeds `lists`, `list-info`, `groups`, `group-info`, `sharees`, group rows in `show`, search pages, group change results, `list-create --group`, and `template-apply`. Groups and smart lists get neither field. Templates keep the `deepLink` they had.
- `list-link NAME` or `list-link --list-id ID` prints both links. `link --list` already meant one link per reminder in a list, so the list's own links have a separate command. It runs through the MCP `run` tool and, in the Codex workspace, the `manage_list_link` form.
- The two links add about 190 bytes per list. MCP's 48 kB limit now drops them before any row. Without that, an account with roughly 40 to 55 lists inside groups would have started losing lists from `lists`.
- `list.updated` events ignore the two fields, so a comparison baseline saved by an older version doesn't report every list as changed.
- `normalizedReminderKitListIdentifier` in `remctl-bridge.swift` strips `/contents` and `/details`. CLI and MCP list targets are still names and numeric ids.

## Routes on macOS

Checked in Reminders on macOS 27.2.1 by opening each link and looking at the window:

| Link | Result |
| --- | --- |
| `REMCDList/UUID/contents` | Opens the list. Checked with ordinary lists, a Groceries list, and a list inside a group. |
| `REMCDList/UUID/details` | Opens the list's Info sheet, with name, color, icon, and list type. |
| `REMCDList/UUID` | Does nothing. |
| `REMCDList/UUID/contents`, for a list created about a second earlier | Did nothing. The same kind of list opened once Reminders had loaded it, about 20 seconds later. |

Federico had already seen `/details` open List Info on iOS, and the bare link do nothing there. `/managesharedlist` wasn't tested.

## Regression checks

- `tests/test_list_links.py` has 13 tests: link format, which objects have links, `list-link`, the MCP limit, events, and the bridge's parser compiled from its source. The parser test fails on the 2.8.1 bridge.
- One existing assertion in `tests/test_search_batch_location.py` compared a search page's whole `list` object. It now checks the id and title it's about.
- Full suite on `c5bd903`: 1,022 tests, OK, 6 skipped. The UI bundle's tests and type check pass.

## Review

GPT-6.1 Sol (high reasoning) reviewed `1c4e14d` in one round. It found that a search page's `list` object had no links, which `c5bd903` fixes; the reviewer's own script shows the links now. It also noted that the short confirmations from `list-create`, `list-edit`, and `list-rename` have no links. That was kept: they report a status, not a list, and `get_list` returns the links for their `id`. The docs say so.

## Installed acceptance

This Mac's 2.8.1 install was upgraded with `./install.sh --prebuilt` and the notarized app, with no administrator password. All three commands report 2.9.0, and `doctor` reports 17 checks, 0 warnings, 0 failures. On the real account, all 10 lists have correct links and the 5 smart lists and 3 templates have no new fields. A scratch group had no links while the lists inside it did; the scratch lists and groups were deleted afterwards. Fresh MCP sessions report 2.9.0: the standard server lists 21 tools and returns the links from `lists`, `get_list`, `search`, and `run`, and the plugin server lists 70 tools and answers `manage_list_link`. `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header that `build_distribution.py` writes.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `10bd569a-737e-4c9d-8ae9-9f3cc5dc6a08` — Accepted |
| Disk image submission | `431a5069-3d35-4726-bf8a-8c0313380ee2` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `025dbe6f62d65e2c03fcb31136a7807b291a51a7bd8345f6582de5ac526471ee` |
| Release host CDHash | `523806aa77d758d0e46e568dd3269703bef8d604` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.8.1's, so updating from 2.8.1 doesn't ask for an administrator password.

## Coverage limits

Opening a list from `deepLink` on an iPhone is left for Federico to confirm. The disk image's own installer wasn't run on this Mac; the same notarized app was installed with `--prebuilt`.

## Publication

Published on December 15, 2026. The `v2.9.0` tag points to commit `6eec4dd`, which adds the release notes and this validation on top of the build commit `c5bd903`; the disk image was built from `c5bd903`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.9.0) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`025dbe6f62d65e2c03fcb31136a7807b291a51a7bd8345f6582de5ac526471ee`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it.
