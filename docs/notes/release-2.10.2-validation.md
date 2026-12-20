# RemCTL 2.10.2 release validation

RemCTL 2.10.2 fixes the shape of `list` in `show <group> --json` (#95) and the `doctor` header that said "not ready" when only Automation was unverified (#96). The release was built from commit `e73455d`.

## What changed

- **One list shape (#95).** `cmd_show_group` replaced each row's `list` (the list name, from `to_dict`) with an object. It now leaves `list` alone and puts that object, the child list's `id`, `title`, `objectUUID`, `deepLink`, and `infoLink`, in `listDetails`. `group` is unchanged. Nothing in the repository read the old object: the MCP server passes the JSON through, the workspace doesn't call `show` on groups, and the Raycast extension already treats `list` as text.
- **The doctor header (#96).** The header printed `full ready` or `not ready` from `fullReady` alone, while the `capability_host` check below it already treated a host held back only by an unverified permission as running. Both now use `host_settling_permissions`. The header says `ready; Automation not verified` (or `Reminders`, or both) when the host is `ready`, reports no error, has no refused Reminders or Automation grant, and its private helper isn't incompatible. Otherwise it says `not ready`, as before.

## Reproduction and regression checks

- **#96, before the fix.** On the M5 Ultra with 2.10.1 installed: Reminders quit, the host restarted with `launchctl kickstart -k`, and `remctl doctor` printed `Capability Host: not ready` above `[WARN] capability_host: Capability Host is running` and `[OK] effective_access: route=capabilityHost; ready=yes`, while `lists` worked. This is the reporter's output.
- **#95, before the fix.** The M5's Reminders has no list groups, so the bug was reproduced on an in-memory store with a group through the real `show` command path, not by writing to real Reminders.
- `test_show_names_the_list_the_same_way_for_a_list_and_a_group` runs `show Editorial --json` and `show Writing --json` on a store where Writing is a group holding Editorial. Before the fix, `list` was `"Editorial"` from the list and an object from the group.
- `test_doctor_header_says_ready_while_only_automation_is_unverified` checks the header for a fully ready host, a host waiting only on Automation, a host with Reminders refused and Automation pending, and a host with an incompatible private helper and Automation pending. Before the fix, the pending-only case said `not ready`.
- Full suite on `e73455d`: 1,033 tests, OK, 7 skipped. The UI tests and `tsc` pass.

## Review

A GPT-6.1 Sol reviewer read `c495505`. It found one Important issue: the broker's `ready` means only that Full Disk Access is granted, so with Reminders refused, or an incompatible private helper, and Automation still pending, the new header said `ready; Automation not verified`. The `capability_host` check had the same gap and only warned. `e73455d` counts a host as settling only when nothing but an unverified permission keeps it from `fullReady`. The re-check confirmed both cases now say `not ready`, and that pending-only statuses, including ones without `privateProtocol` or `permissions`, still read as ready with a warning. It found nothing else. The same review found no reader of the old group object.

## Installed acceptance

On the M5 Ultra (macOS 27.2.1), 2.10.1 was upgraded with `./install.sh --non-interactive --release 2.10.2 --doctor`, which downloads the public release. A dry run first said no password was needed, and the install exited 0 with no prompt.

- The installer restarted the host while Reminders was closed, and its `doctor` run printed `Capability Host: ready; Automation not verified; protocol 2/2`.
- After Reminders was opened in the background, the host verified Automation. `doctor` printed `Capability Host: full ready` and reported 17 checks, 0 warnings, 0 failures.
- The host's CDHash is `27d8027db192fdf707667e4c88edaae1b68d0d90`. Its Full Disk Access, Reminders, Automation, and Contacts grants are still authorized. No `*.remctl-transaction-backup` files were left.
- Over raw JSON-RPC, `remctl mcp serve` answers 2.10.2 with 21 tools, a ready `doctor`, and a `lists` read; plugin mode lists 70 tools. The Claude Code plugin's launcher gives the same result.
- The Tailscale endpoint returns 401 without its bearer token, and 2.10.2 with 21 tools and a `lists` read with it.
- The Codex plugin was refreshed to 2.10.2 (build `43951c25b1da7ab3`). The Claude Code plugin was updated to 2.10.2 in all ten Claude Code profiles on the M5, plus `claude_quaternary`'s project scope.
- `scripts/verify_installed_surfaces.py` matches every installed file except `remctl`, whose only difference is the launcher header.

PROLED wasn't updated in this pass.

## Signed and notarized artifact

Both apps and the disk image were accepted by Apple, stapled, and validated, and pass Gatekeeper.

| Artifact | Verification value |
| --- | --- |
| App submission | `2ef5f4c7-868a-4ae6-9f6f-1bbd2cb92c73` — Accepted |
| Disk image submission | `cab4dfd3-2a77-4e97-8fd4-be7f4734393d` — Accepted |
| `RemCTL-arm64.dmg` SHA-256 | `68ed06bca1b49491f5b694cde101844cbf4ac0135b8f23b65bdfb77f575fb2ef` |
| Release host CDHash | `27d8027db192fdf707667e4c88edaae1b68d0d90` |
| Bundled protected runtime ID | `fbf1087a4a16296673314590202c7958ca2acd63a8515be45bdae8f047e022f5` |

The runtime ID matches 2.10.1's and 2.10.0's, so updating from either doesn't ask for an administrator password.

## Coverage limits

`show <group> --json` was checked on a test store, not on a real Reminders group, because the M5 has none. The disk image's own installer wasn't run; the M5 installed the same disk image through the checkout's `--release` download.

## Publication

Published on December 20, 2026. The `v2.10.2` tag points to the build commit `e73455d`; these notes were added after it. The repository has no GitHub Actions workflows, so the commit has no checks; the gate was the full suite above. The [public release](https://github.com/viticci/remctl/releases/tag/v2.10.2) is the latest release, not a draft or prerelease. The disk image was downloaded without authentication through the `latest` URL: its bytes, GitHub's asset digest, and SHA-256 (`68ed06bca1b49491f5b694cde101844cbf4ac0135b8f23b65bdfb77f575fb2ef`) match the verified build, its stapled ticket validates, and a quarantined copy passes Gatekeeper as Notarized Developer ID. Issues #95 and #96 were closed with a note pointing to the release.
