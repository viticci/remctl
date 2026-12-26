# RemCTL 2.11.4 release validation

RemCTL 2.11.4 makes reads faster on a busy Mac. It was built from commit `968282a` and published on December 26, 2026.

## What changed

- The Capability Host's LaunchAgent sets `ProcessType: Interactive`. Without it, macOS ran the host and every command it starts at priority 20; ordinary programs run at 31. The three places that compare this file exactly (`install.sh`, `uninstall.sh`, and `doctor`) accept it, and the installer and uninstaller still accept the older file.
- The service for other devices moves from `Background` (priority 4) to `Interactive`. An update changes that one key in an existing file, as part of the installer's transaction, then loads the service again. A plain restart would keep the old setting.
- `test_codex_server_is_found_however_its_table_is_written` passes on Python 3.10, which has no TOML parser.

## Before and after

`remctl today --json` and `mailctl inbox` in turns on the same Mac, in seconds. MailCTL shows how busy the Mac was.

| Mac | Version | Reads | Median | Worst | MailCTL median | Load, median |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| M5 Ultra | 2.11.3, two runs | 30 | 3.87 | 60.0 | 0.45 | 172 |
| M5 Ultra | 2.11.4, four runs | 60 | 2.24 | 5.2 | 0.51 | 184 |
| PROLED | 2.11.3, first run | 12 | 2.15 | 4.3 | 0.23 | 72 |
| PROLED | 2.11.3, second run | 12 | 1.20 | 8.5 | 0.23 | 34 |
| PROLED | 2.11.4 | 12 | 0.71 | 0.8 | 0.23 | 82 |

At a load of 160 on the M5 Ultra, the host's part of a read takes 0.46 seconds. Most of the remaining 1.5 seconds is the `remctl` command starting.

`lists` over Tailscale on the M5 Ultra: five of five timed out at 45 seconds on 2.11.3 (load about 170). Six of six took about 1 second on 2.11.4 (load about 158).

Priorities on 2.11.4: the host, its service process, the processes it starts, and the device service all run at 31 or higher on the M5 Ultra. So do the host and its processes on PROLED, which has no device service.

## Regression checks

- 1,058 tests on `968282a`. The whole suite ran on the M3 Ultra over SSH, where four modules had failures caused by that session (no window focus, no Codex, different disk access, short time limits). Those four modules pass in full on the M5 Ultra. Real settings were identical before and after.
- The disk image's installer, in throwaway folders: it doesn't create the device service's file, a failed update restores both service files byte for byte, and an update changes only `ProcessType`. The six PATH checks pass.

## Review

GPT-6.1 Sol reviewed the first commit and found two important problems and a minor one, all fixed in `968282a`: a custom LaunchAgent folder hid the device service's file, a restart with the old setting counted as a reload, and the uninstaller ignored that file's backup. A second review of the fixes found nothing new. It noted an older problem: if the installer receives a TERM signal just after it swaps the files, it can end as if it had succeeded and leave backups behind.

## Signed and notarized artifact

| Artifact | 2.11.4 |
| --- | --- |
| App submission | `fe853532-dbf3-4164-ac08-7387b72ba618` |
| Disk image submission | `90b599f5-fdbe-4fa1-a1d2-48875e254467` |
| `RemCTL-arm64.dmg` SHA-256 | `4ccdd2bd2109a2bf60e4b7b2e26911e4e2b03a895c0eeafb5db64e7281bc8ea8` |
| Release host CDHash | `aa674d86ead7b21a27b185ed41bce49fbbc2bea8` |

The protected runtime ID is still `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`, so updating from 2.10.1 or later doesn't ask for an administrator password.

## Installed acceptance

- **M5 Ultra (macOS 27.2.1)** was updated from the disk image itself in 48 seconds at a load above 130. The installer finished without the error 2.11.3's gave, and verified the device service. In that service's file only `ProcessType` changed; its token, port, and address are the same.
- **PROLED (macOS 27.3)** was updated from source at `968282a` to keep its permissions.
- On both, `doctor` has 17 checks and no failures, and new MCP sessions answer 2.11.4 with 21 tools (70 for the plugin) and read the lists. The host's LaunchAgent is the only setting that changed on PROLED. The tailnet endpoint returns 401 without its token.

## Coverage limits

The installer still waits 25 seconds for the device service to answer. That was enough at a load above 130, but a slower start would still end with an error, with the new version installed. A real failed update with the services running wasn't tried; only simulated ones were. A browser download wasn't installed again, because that step didn't change.

## Publication

The `v2.11.4` tag points to the build commit `968282a`; these notes came after it. The [public release](https://github.com/viticci/remctl/releases/tag/v2.11.4) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL and is byte-for-byte the installed one.
