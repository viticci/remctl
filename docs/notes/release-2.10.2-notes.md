# RemCTL 2.10.2

RemCTL 2.10.2 fixes two reports from the same reader: one JSON shape and one confusing `doctor` line.

**Fixes**

- `show <group> --json` reports `list` as the list's name, as `show <list> --json` does. It used to be an object for groups, so a script that read `.list` as text broke when given a group name. The list's `id`, `objectUUID`, and links moved to a new `listDetails` field. ([#95](https://github.com/viticci/remctl/issues/95))
- `remctl doctor` no longer says "Capability Host: not ready" when the host works and only Automation is unverified, which happens whenever Reminders is closed. The line now says `ready; Automation not verified`, matching the checks below it. ([#96](https://github.com/viticci/remctl/issues/96))

Thanks to @Sub-lime-time for both reports. See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or 2.10.0 doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
