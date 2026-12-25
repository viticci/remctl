# RemCTL 2.11.0 and 2.11.1 release validation

RemCTL 2.11 connects Google Antigravity and fixes two Ctrl-C bugs in setup. 2.11.0 was built from commit `13b696c`. Installing it on a second Mac showed a crash, and 2.11.1, built from `c9d98bf`, fixes that. Both were published on December 25, 2026; 2.11.1 replaces 2.11.0.

## What changed

- **Antigravity.** `antigravity` is a client like the others in `onboard`, `mcp install`, `uninstall`, `status`, and `doctor`. It counts as installed when `agy` is found, or when `~/.gemini/antigravity` or `~/.gemini/antigravity-cli` exists. `~/.gemini` alone doesn't count, because Gemini CLI uses it. RemCTL writes one entry in `~/.gemini/config/mcp_config.json`.
- **Installing again** keeps `disabled`, `enabledTools`, `disabledTools`, `tools`, and `timeoutSeconds`, which Antigravity stores in the same entry. Only `"disabled": true` means turned off. An empty or blank file counts as empty; a file that isn't valid JSON is left alone.
- **Ctrl-C at the PATH question** means no, and the installer goes on to guided setup.
- **Ctrl-C during a permission request** ends without a Python traceback, says RemCTL is installed, and gives the command to finish later.
- **Gemini app for Mac.** Documentation only.

The behavior follows @cclements's pull request for MailCTL, [mailctl#1](https://github.com/viticci/mailctl/pull/1).

## The crash in 2.11.0

RemCTL looks for `agy` on PATH, then in four usual folders, including `/usr/local/bin`. On one Mac only root can open that folder. `Path.is_file()` raises `PermissionError` there on Python 3.13, which RemCTL ships, so `mcp status`, plain `mcp install`, and setup stopped with a traceback, and `doctor` showed a warning. Before 2.11 the same lookup could fail only if `claude` or `codex` was missing too.

2.11.1 uses `os.path.isfile()`, which returns False. The tests hadn't caught it because they run on Python 3.14, where `Path.is_file()` returns False as well. The new test was shown failing on the shipped 3.13.15.

## Regression checks

- Seven new or extended tests, in `test_mcp_server.py`, `test_cli.py`, and `test_install_lifecycle.py`. Both Ctrl-C tests fail on 2.10.5.
- Full suite on `c9d98bf`, split into parallel processes: 1,050 tests, 7 skipped, 0 failures. The UI tests and `tsc` pass.
- `test_installer_accepts_the_old_hosts_python` failed once on a busy Mac. Its stand-in listener closed connections at once, and macOS can't name the process behind a closed connection. The listener now keeps them open, as the broker does.

## Review

GPT-6.1 Sol reviewed `f090aae` and found one problem: `doctor` left out that Antigravity was turned off when another app's connection needed a repair. That is fixed in `13b696c`, and a second reviewer found nothing wrong with the fix. A third checked 2.11.1's fix and found nothing wrong with it, but reported two older gaps of the same kind, which were not changed: RemCTL still stops if `~/.local/bin` links to a folder you can't open, or if `/Applications/Codex.app` or Tailscale's app can't be opened.

## Checks on the disk image

Each ran from 2.11.1's notarized, quarantined disk image on macOS 27.2, with its own empty home folder.

| Check | Result |
| --- | --- |
| Ctrl-C at the PATH question | Installed, profile unchanged, ends with the command and the line to add |
| Ctrl-C while waiting for Reminders access | No traceback; says RemCTL is installed and how to finish |
| Both, one after the other | Guided setup still starts, then ends the same way |
| Ctrl-C in `remctl onboard` and a first `remctl today` | No traceback |
| Antigravity's real `agy` 1.6.4 | Finds RemCTL, loads all 21 tools, turns it off and on; reinstalling keeps a turned-off tool; uninstalling keeps another server |
| A commands folder that can't be opened | `mcp status` and `mcp install` work; 2.11.0 fails the same check |
| 2.10.5's nine PATH checks, with bash and fish 4.10 | Pass |

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | 2.11.1 | 2.11.0 |
| --- | --- | --- |
| App submission | `7bb3f71c-56dd-461c-93b8-3987e2d61132` | `017d30f5-60bf-46e3-8826-8b7ff0619bea` |
| Disk image submission | `17bf2e86-5382-4e07-8184-e75b0faa688b` | `ddeb8d28-0b99-470d-bd20-ef318b7d77ef` |
| `RemCTL-arm64.dmg` SHA-256 | `97df23697d639bc3acec702451e608d61e7a8ec475946c9a91c5efd416606a0a` | `df033bab9e3cd7c37c17f6b197f6debe99d015ab936c59a66c4374bec6e69976` |
| Release host CDHash | `671eeeb8240827cf9a8c18f13febd7847433287a` | `04c71cbdee56defcc9cc68afe9d6d8cda669848f` |

The bundled protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`, as in 2.10.1 and later, so updating doesn't ask for an administrator password.

## Installed acceptance

- **M5 Ultra (macOS 27.2.1)** went from 2.10.4 to 2.11.0 and then 2.11.1 with `./install.sh --non-interactive --release <version> --doctor`, which downloads the public release. No password was needed.
- **PROLED (macOS 27.3)** runs a source build signed with a local certificate, so it was updated from source to keep its permissions. 2.11.1 was tried there before it was published, with `/usr/local/bin` still closed: `mcp status` works, and Antigravity can be connected and disconnected in a throwaway home.
- On both, `doctor` reports `full ready`, 17 checks, 0 warnings, 0 failures. Permissions, settings, and connections are unchanged, `lists` reads real reminders, and the MCP server answers 2.11.1 with 21 tools. The Claude Code and Codex plugins, where installed, are on 2.11.1. On the M5 Ultra the tailnet endpoint returns 401 without its token and 2.11.1 with it.

## Coverage limits

RemCTL itself wasn't tried in the Gemini app, and the Antigravity app wasn't opened; its `agy` command was used without signing in. The permission checks use a stand-in for the macOS prompt. **Install RemCTL** wasn't double-clicked, and nobody has tried this on a new Mac.

## Publication

The `v2.11.1` tag points to the build commit `c9d98bf`; these notes were added after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.11.1) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 match the verified build, its stapled ticket validates, a quarantined copy passes Gatekeeper as Notarized Developer ID, and the five Ctrl-C and Antigravity checks pass from it. 2.11.0's release page now points to 2.11.1.
