# RemCTL 2.10.3

RemCTL 2.10.3 updates the Full Disk Access guidance for macOS 27.3.

**Fixes**

- macOS 27.3 can offer 'Choose Folders' when you turn on Full Disk Access. RemCTL can't use it: macOS treats the Reminders data folder as app data, and a folder grant can't reach it. Every place RemCTL explains the Full Disk Access step now says to pick 'Bypass System Protections' instead: the store error, `remctl doctor`, `remctl permissions full-disk-access`, and the helper window. The README explains [why 'Choose Folders' doesn't work](https://github.com/viticci/remctl#why-choose-folders-doesnt-work). ([#97](https://github.com/viticci/remctl/issues/97))
- When the host is running but lacks Full Disk Access, `remctl doctor` now names the host and tells you how to grant it, instead of saying the host is unavailable.
- On macOS 27.3, the System Settings link lands on Privacy & Security instead of Full Disk Access. The guidance no longer claims it opened Full Disk Access, and tells you to click it if it isn't open.

Thanks to @Howling-Dog for the report. See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.2 or 2.10.1 doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
