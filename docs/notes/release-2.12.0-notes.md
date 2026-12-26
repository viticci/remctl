# RemCTL 2.12.0

RemCTL's commands now live in `~/.local/bin`, the folder most command-line tools use.

- **You don't have to change anything.** Updating moves `remctl`, `rctl`, and `reminders` out of `~/bin` and leaves links there, so your scripts, AI apps, and Terminal keep working. If you chose another folder for the commands, they stay in it. If you chose `~/bin` yourself, they move too, because RemCTL never recorded that choice; the links keep it working. Thanks to @alessionossa ([#98](https://github.com/viticci/remctl/issues/98)).
- **Stopping the installer is safe.** Closing the window or pressing Control-C partway puts the previous version back. Before, a request to quit at the wrong moment could leave backup files that blocked the next update.
- **A failed update cleans up after itself.** If the previous version's service doesn't start again, the message tells you how to start it.
- **Other tools keep their names.** If another tool owns `rctl` or `reminders`, RemCTL leaves it alone and installs the rest.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details, and [how to go back](https://github.com/viticci/remctl/blob/main/docs/installation.md#the-move-from-bin) to the old folder.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
