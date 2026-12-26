# RemCTL 2.12.1 release validation

RemCTL 2.12.1 fixes the uninstaller's folder check and an update that old files could block. It was built from commit `a6ac759` and published on December 26, 2026.

## What changed

- The uninstaller checks every folder its files leave before it removes anything: `Client/completions`, the settings folder and its parent, and an old custom LaunchAgents folder. It no longer refuses because of a read-only commands folder whose `remctl` belongs to another tool.
- Files from an early RemCTL that no install record lists stay in the commands folder, and the installer and uninstaller name them. The 1.x docs offered `PREFIX="$HOME/.local"`, so `~/.local/bin` can have such files. 2.12.0 made it the recorded commands folder, and the next update then stopped without a Terminal. PROLED had one such file.
- Tests no longer write an events database into the real settings folder.

A first build, from `ada21f7`, was installed on the M5 Ultra but never published, because PROLED's update found the second problem.

## Upgrades tested with the published file

127 checks in throwaway homes, no failures:

- 2.11.4 and 2.12.0 to 2.12.1, then an uninstall with and without `--keep-config`, and with read-only folders, where nothing is removed.
- The old completion file from PROLED, and the rest of a real 1.7.1 install with `PREFIX=~/.local`: 2.12.0 can't update itself, 2.12.0 updates to 2.12.1, 2.12.1 updates to itself, and an uninstall leaves the same files.

## Regression checks

The full suite ran on `a6ac759`, split between the M5 mini and the M5 Ultra. Two results need a note. A 3-second limit in `test_capability_host_runtime` was missed by 0.18 seconds on the busy mini; the file passed when run alone. `test_default_rejects_local_signature_before_installing` needs a locally signed app and passes with one. The new tests fail on the code before their fix.

## Review

GPT-6.2 Sol reviewed each change. The first round found two ways the uninstaller could still stop halfway and one wrong refusal, all fixed in `bfa5d21`; a second round found nothing to fix there. One minor case stays: an empty completions folder with mode 0400 still blocks the uninstall, with nothing removed.

The review of `a6ac759` found no fault with old files. It asked to keep Python's `.pyc` caches, which no record lists. Not adopted: Python makes them from RemCTL's own recorded files, and they go with that install, as before. In a folder with unrecorded files, the caches stay too.

## Signed and notarized artifact

| Artifact | 2.12.1 |
| --- | --- |
| App submission | `dd34e223-ea82-49b4-855a-740a30ef685c` |
| Disk image submission | `1256339c-5184-447d-987a-2dfa78a7bd3d` |
| `RemCTL-arm64.dmg` SHA-256 | `327b1bb9be762d3c9f8c8b370451adf1ccd6d7bbb7da578d0408ff9b07eed2a5` |
| Release host CDHash | `c996648df36118b8640ba11c3148e13ab28bdbc9` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`.

## Installed acceptance

- **M5 Ultra** was updated from the disk image. **PROLED** was updated over SSH from source at `a6ac759`, with its old file in place; the file has the same checksum, inode, and date afterwards.
- On both, `doctor` has 17 checks and no failures, both command paths read today's reminders, and MCP answers 2.12.1. The device service on the M5 Ultra answers over Tailscale and returns 401 without its token.
- AI app settings, shell profiles, and permissions are unchanged.

## Coverage limits

A double-click install, a real uninstall, and the Terminal question on a real install weren't tried for this version. After an uninstall, a new install with old files still in `~/.local/bin` asks about them, as before; without a Terminal it stops.

## Publication

The `v2.12.1` tag points to the build commit `a6ac759`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.12.1) is the latest release, and its disk image, downloaded through the `latest` URL, is byte-for-byte the installed one.
