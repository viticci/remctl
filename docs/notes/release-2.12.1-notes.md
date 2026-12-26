# RemCTL 2.12.1

This update fixes the installer and the uninstaller. Nothing else changes.

- **Old files no longer block an update.** If you once installed RemCTL 1.x in `~/.local/bin`, some of its files could still be there, and they stopped the first update after 2.12.0. They now stay where they are, and the installer tells you their names. RemCTL doesn't use them, so you can delete them.
- **Uninstalling no longer stops halfway.** 2.12.0 was meant to check every folder before it removes anything, but it missed a few. It now also checks the shell completions, the settings folder and the folder that holds it, and a LaunchAgent in a custom folder. If you can't open or write to one of them, it tells you which one and removes nothing.
- **Uninstalling no longer refuses for no reason.** A read-only commands folder whose `remctl` belongs to another tool doesn't stop it, because RemCTL has nothing to remove there.

If you're updating from 2.11.4 or earlier, your commands also move to `~/.local/bin`, and the old paths keep working. See the [2.12.0 notes](https://github.com/viticci/remctl/releases/tag/v2.12.0).

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
