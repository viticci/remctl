# RemCTL 2.12.0 release validation

RemCTL 2.12.0 moves the commands from `~/bin` to `~/.local/bin` (#98) and fixes the installer's handling of interruptions and failures. It was built from commit `675690c` and published on December 26, 2026.

## What changed

- New installs put `remctl`, `rctl`, and `reminders` in `~/.local/bin`. An upgrade moves them there from `~/bin` in the installer's one transaction and leaves links in `~/bin`. A folder somebody chose stays. The install record now says whether the folder was chosen.
- TERM, Ctrl-C, and a closing window restore the previous version until the switch is complete. The old signal handler read the status of the last command, which could be 0, and took the stop for a success.
- A failed update whose old service doesn't start again no longer leaves stage folders. That happened on the M5 Ultra on December 26 and left five of them.
- Changed files the user agrees to move to the Trash stay in place until the new version is active.
- The uninstaller checks every folder it cleans up before it removes anything.
- A new install on a Mac with Raycast gets a temporary `~/bin/remctl` link, until the Store has the extension version that also looks in `~/.local/bin` (raycast/extensions#35550).

## Upgrades tested

Real published installers in throwaway homes: 1.7.1, 2.0.0, 2.2.0, 2.7.2, 2.7.3, and 2.11.4. For each one: 2.12.0 fails at its last step and every file is back; 2.12.0 installs; both paths run; uninstalling leaves nothing in either folder; the old version installs and runs again. This was repeated with the published app: 94 checks, no failures. 2.11.4 also installs straight over 2.12.0 and keeps `~/.local/bin`.

A virtual machine with macOS 26.5.2, starting from the public 2.11.4 disk image: a double-click upgrade to this disk image kept the Reminders and Automation grants (same dates), the shell profile, a test reminder, and an AI app entry that names `~/bin/remctl`. Going back to 2.11.4 worked both ways the docs describe. Going back, and the first upgrade, used the build before the last fix to PATH lookups; the double-click upgrade was repeated with the published file.

Source builds, 2.11.4 to 2.12.0 and back, with and without uninstalling: the app's signing requirement, which macOS permissions depend on, was the same after every step.

## Regression checks

- The installer tests ran on the M5 mini and the M5 Ultra, everything else on the M5 Ultra. Two tests failed for reasons outside the code. One needs a certificate from the keychain; it failed because the tests now use a temporary home, was corrected in `5bd5e74`, and passes. The other expects a locally signed app and was given the notarized one.
- Installer tests now refuse to run with any path outside `/private/tmp` or a real `remctl` on PATH. Settings, LaunchAgents, and command folders had the same checksums before and after.
- The new tests for TERM, stage folders, the Trash, foreign commands, read-only folders, Raycast, and folders that can't be opened each fail on the code before their fix.
- PROLED has a `/usr/local/bin` that only root can open. The published file installs, upgrades, runs, and uninstalls there in a throwaway home.

## Review

GPT-6.2 Sol reviewed the change and found four things to fix, all fixed: approved files went to the Trash too early, a leftover record could offer another tool's command for the Trash, uninstalling could leave dead links in `~/bin`, and Raycast wasn't noticed before its first launch. A second round on those fixes found that two changed files with the same name could overwrite each other in the Trash; that is fixed too. One point was not adopted: uninstalling removes a `~/bin` link with RemCTL's name and target even if the user made it.

A third round, after publication, checked only the last fixes. The uninstaller's new check has gaps, all with unusual permissions: it can still stop halfway if `Client/completions`, the folder that holds `~/.config/remctl`, or an old custom LaunchAgents folder is read-only, and it refuses without need if the commands folder is read-only and its `remctl` now belongs to another tool. Earlier versions had no such check at all, so 2.12.0 is no worse in the first three cases. They are left for the next release.

## Signed and notarized artifact

| Artifact | 2.12.0 |
| --- | --- |
| App submission | `4ca5123e-cb08-4ffb-96fa-74ac6d591a6a` |
| Disk image submission | `044d5290-27fc-4dff-9dce-ab5548b2d6b5` |
| `RemCTL-arm64.dmg` SHA-256 | `78353105d091cb3deebc6328b4098b10fc48918aa672ba8abd22d47070a68e96` |
| Release host CDHash | `82d2a0fc8d7e2a0828d7e249c970ac0a266a07d7` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`, so updating from 2.10.1 or later doesn't ask for an administrator password.

## Installed acceptance

- **M5 Ultra (macOS 27.2.1)** was updated from the disk image. **PROLED (macOS 27.3)** was updated from source at `5bd5e74` to keep its permissions.
- On both, `doctor` has 17 checks and no failures, `~/.local/bin/remctl`, `~/bin/remctl`, and `~/bin/rctl` read today's reminders, and new MCP sessions through either path answer 2.12.0 with 21 tools (70 for the Codex plugin).
- AI app settings, shell profiles, and `~/.codex/config.toml` are unchanged. The device service's file on the M5 Ultra now names the new path; it answers over Tailscale and returns 401 without its token.

## Coverage limits

A real failed update with the services running wasn't tried; only simulated ones were. Moving a changed file to the Trash with macOS's own `trash` command wasn't tried in a real install. The virtual machine has no Tailscale, so the device service was checked only on the M5 Ultra. The updated Raycast extension passes lint and build and finds the command in each layout, but wasn't run in Raycast.

## Publication

The `v2.12.0` tag points to the build commit `675690c`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.12.0) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL and is byte-for-byte the installed one.
