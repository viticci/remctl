# RemCTL 2.10.1

RemCTL 2.10.1 fixes an update that stopped halfway when you closed the Terminal window.

**Fixes**

- Closing the Terminal window while an update says "Starting and verifying capability host…" now puts the previous version back. Before, the update stopped halfway: `rctl` and `reminders` were missing, and leftover `*.remctl-transaction-backup` files blocked every later install and uninstall.
- If an earlier install left those files, the installer and uninstaller now print one command that moves them all to the Trash. Paste it in Terminal, then run the installer again.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.0 or 2.9.0 doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
