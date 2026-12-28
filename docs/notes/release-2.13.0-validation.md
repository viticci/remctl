# RemCTL 2.13.0 release validation

RemCTL 2.13.0 adds a port option for Tailscale access (#101), installs from an account that isn't an administrator (#100), and supports the final MCP Events extension (#99). It was built from commit `bf6ee90` and published on December 28, 2026.

## Reproduced first, on 2.12.1

- #99: `server/discover` had no events entry under `capabilities.extensions`.
- #100: in a macOS 26.5.2 virtual machine, opening Install RemCTL from a standard account stopped with "casey is not in the sudoers file".
- #101: `--https-port` didn't exist, and `--port` only changes the local port.

## Tested with the notarized disk image

**Standard account, in the virtual machine.** Over SSH and with `--non-interactive`, the installer stops, says why, and leaves nothing behind. On the Mac's screen, macOS shows its administrator dialog, with the reason in Terminal. Cancel changes nothing. With an administrator's name and password, the install finishes for the standard account, and the protected Python belongs to root. Installing again asks for nothing.

**Administrator account, in the virtual machine.** The installer asks for the password in Terminal, as before, for both a notarized and a locally signed app. The install itself couldn't finish there, because that account had no desktop session.

**The port option, in the virtual machine, with a stand-in for `tailscale`.** The installed command and its real service set up port 8443, kept it on a repair, and moved to 8444, with the new route up before the old one went. A port with Funnel on and a port with another tool's `/remctl` were refused with nothing changed. `doctor` warned when Funnel was turned on later. Uninstalling removed only RemCTL's route.

**Upgrades, in throwaway homes.** 2.12.1 and 2.11.4 to 2.13.0, a 2.13.0 update that fails and restores 2.12.1, 2.13.0 over itself, and an uninstall that keeps the settings. The Tailscale settings stayed the same, and no update mentioned an administrator.

## Events

A subscription saved by 2.12.1's own code, with one event still waiting, was opened by 2.13.0's code. The waiting event and a new one were both delivered and correctly signed, without subscribing again.

| Change | Clients of the final spec | Draft clients and saved subscriptions |
| --- | --- | --- |
| Error numbers | −32023 to −32027 | −32011 to −32015, as before |
| `webhook-id` | its own random ID, kept across retries | equal to `eventId`, as OpenAI's guide requires |
| `410 Gone` | ends that delivery only | the same; 2.12.1 stopped the subscription |
| Missing `Mcp-Name` | refused if the client declares the extension | accepted, as before |

RemCTL treats a client as final when it sends `Mcp-Name` with an event call or declares the extension. Over stdio only the declaration counts, because there are no headers.

## Regression checks

The suite ran in parallel, with a temporary home for each job. Everything outside the installer modules ran on `bf6ee90`. The installer and packaging modules ran on `9cc0129`; the two later commits don't touch the installer. No failures. The new tests for the review's findings fail on the code before their fix.

## Review

GPT-6.1 Sol reviewed the release against the final spec, the draft, and OpenAI's guide, in three rounds.

1. `webhook-id` was still taken from `eventId` for final clients, and a repair or uninstall could replace or remove another tool's route on a port RemCTL had used. Fixed in `7041989`.
2. After a custom local port was changed with `mcp serve --http --port`, RemCTL no longer recognised its own route. Fixed in `bf6ee90`.
3. One rare case stays open, below.

## Signed and notarized artifact

| Artifact | 2.13.0 |
| --- | --- |
| App submission | `d340b9fd-f5ed-4d83-86a8-5bc145b2b6cc` |
| Disk image submission | `24e89a18-b803-4037-b5d3-0f1e98c6141d` |
| `RemCTL-arm64.dmg` SHA-256 | `a245c03bf9c827d1fdc05906f488578adb3f3c257ea0134ec15ba9b0db77f116` |
| Release host CDHash | `6e86158cd9de7a931be3ce7ea0736da85ff62c1c` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`.

## Installed acceptance

- **M5 Ultra** was updated from the disk image and **PROLED** over SSH from source at `bf6ee90`.
- On both, `doctor` has 17 checks and no failures, both command paths read today's reminders, and MCP answers 2.13.0 with 21 tools.
- The device service on the M5 Ultra answers over Tailscale on port 443, as before, and returns 401 without its token. All Tailscale routes are identical before and after.

## Known gaps

- If you changed a custom local port with `mcp serve --http --port`, and Tailscale then fails while RemCTL repairs the route, RemCTL stops recognising its old route. The next repair refuses and prints the command that clears it; an uninstall leaves the route. Fixed on `main` after the release.
- `install.sh --dry-run` on a new Mac leaves three empty folders, and uninstalling leaves the zsh completion file. Both were so in 2.12.1.
- No real ChatGPT or other client subscribed to events, and no real Tailscale route was moved to another port.

## Publication

The `v2.13.0` tag points to the build commit `bf6ee90`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.13.0) is the latest release, and its disk image, downloaded through the `latest` URL without signing in, is byte-for-byte the installed one.

## After publication: the protected Python's links

MailCTL found that the administrator dialog runs with umask 077, which left its Python's links at 0700 for a standard account. Checked for RemCTL with the public 2.13.0 disk image, as a first install from a standard account through the real dialog, in a macOS 26.5.2 guest. All six links in `/Library/RemCTL/Python/fbf1087a…` were `lrwxr-xr-x`. The host ran, `doctor` reported no failures, and after `onboard` the account created and read a reminder.

2.13.0 is safe because its app ships 0755 links and the copy keeps their modes. When the links in the app were set to 0700 on purpose, 2.13.0's host installed them at 0700, and the standard account's check failed with "python3 couldn't be opened because you don't have permission to view it". From `main`, the host sets every link to 0755 itself, and the same check passes.
