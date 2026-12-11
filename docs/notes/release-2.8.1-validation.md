# RemCTL 2.8.1 release validation

RemCTL 2.8.1 removes pip from the bundled Python (#91) and gives the Capability Host and its Reminders helpers the calendars entitlement (#92). The release was built from commit `ddd5350`.

## What changed

- `scripts/build_distribution.py` deletes `lib/python3.13/ensurepip` and every `site-packages/pip*` entry from the prepared runtime, next to the `bin/` trim it already did. `RUNTIME_FORMAT` is now 2, so a cached runtime that still has pip is never reused. The protected runtime ID changes from `e27e0d8b…` (2.7.2 to 2.8.0) to `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5`.
- The host's entitlements add `com.apple.security.personal-information.calendars`. `remctl-bridge` gets it beside `addressbook`, and `remctl-private` gets it alone, in both the `CapabilityRuntime/bin` and `Client` copies.

## Issue checks

- #91: `test_two_builds_share_one_signed_runtime` now puts pip, its dist-info, its vendored `cacert.pem`, and ensurepip's wheel in the fake archive. It fails on the base commit and passes with the fix. The release's Python has no file whose name contains `pip`, no `.whl`, and no `cacert.pem`; `import ensurepip` and `python -m pip` both fail; `ssl`, `sqlite3`, `json`, and `venv` import.
- #92: every signed binary that touches Reminders carries the entitlement, under the hardened runtime, in the notarized app and in this Mac's installed copy.
- #92 wasn't reproduced. On macOS 27.2.1 (this Mac and the M3 Ultra), a throwaway Developer ID app with the hardened runtime and no calendars entitlement still reached tccd's prompt for Reminders, and on this Mac Federico allowed it. tccd never logged the reporter's "requires entitlement com.apple.security.personal-information.calendars but it is missing" line in these runs. The entitlement is the documented hardened-runtime requirement for calendar data and is what the reporter's log names, so it ships; whether it ends the reporter's wait needs their confirmation.

## Regression checks

- `tests/test_distribution.py`: 18 tests, OK, 6 skipped. Full suite on `ddd5350`: 1,009 tests, OK, 6 skipped.
- The UI bundle's tests and type check pass, and its build updated `REMCTL_PLUGIN_BUILD`.

## Review

GPT-6.1 Sol (high reasoning) reviewed the change and the release build in one round and reported no findings. It checked all 1,240 runtime manifest entries against the release, the entitlement on all five binaries, that the trimmed Python imports RemCTL's modules and rebuilds the sealed archive byte for byte, that format 2 bypasses a base-commit cache, and that the version bump covers every file the 2.8.0 bump changed.

## Installed acceptance

This Mac's 2.8.0 install was upgraded with `./install.sh --prebuilt` and the notarized app, after the new protected runtime was installed once with an administrator password. All three commands report 2.8.1. `doctor` reports 17 checks and 0 failures; its two Automation warnings cleared after `open -g -a Reminders`, as described for #90. A live `lists` read returned 10 lists. The installed MCP server reports 2.8.1, lists 21 tools, and answers `lists`. The installed host's CDHash is `96e333697b27649a14784d5d02e38a6e0b155366`, and existing permission grants carried over. `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header that `build_distribution.py` writes.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated. A quarantined copy of the disk image passes Gatekeeper as Notarized Developer ID, and so do both apps inside it. The disk image's host reports 2.8.1.

| Artifact | Verification value |
| --- | --- |
| App submission | `9d519ee6-962a-4dc6-a265-6ed9fb9c5720` — Accepted |
| Disk image submission | `27b294f2-d68b-44a0-b833-0ecab45d3172` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `ffb7d6f2cb9177b77ad25faa3c11341c58b89c3bd03b72f0880232b05bd9e0f9` |
| Release host CDHash | `96e333697b27649a14784d5d02e38a6e0b155366` |
| Bundled Python | `3.13.15` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

Updating from any earlier download asks for an administrator password once, because the runtime ID changed.

## Coverage limits

No fresh Reminders prompt was shown for the RemCTL Capability Host itself: this Mac's host already has access, and resetting it would remove Federico's grant. The first notarization attempt stopped because a check ran the bundled Python without `-B`, which wrote `.pyc` files into the signed app; the app was rebuilt from the same tree with the same runtime ID before the accepted submission.

## Publication

Published on December 11, 2026. The `v2.8.1` tag points to commit `935cff1`, which adds the release notes and this validation on top of the build commit `ddd5350`; the disk image was built from `ddd5350`. The [public release](https://github.com/viticci/remctl/releases/tag/v2.8.1) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`ffb7d6f2cb9177b77ad25faa3c11341c58b89c3bd03b72f0880232b05bd9e0f9`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. `scripts/download_release.sh --dry-run` also verified it.
