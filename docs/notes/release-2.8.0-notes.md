# RemCTL 2.8.0

RemCTL 2.8.0 adds a native Raycast extension and fixes busy-host errors, lost location alarms, two private list colors, a plain `./install.sh`, project MCP setups, and `doctor`'s Automation advice.

**New**

- **A Raycast extension.** It has commands for Today, Upcoming, Flagged, search, lists, adding and quick-adding reminders, a menu bar item, Recently Deleted, and templates, and it covers every RemCTL write. Raycast AI gets 27 RemCTL tools that ask before every change, plus `@` mentions for reminders and lists. Views open from a shared cache and refresh in the background. If RemCTL is missing or not set up, the extension shows the next step instead of an error. It's been submitted to the Raycast Store; until it's listed, [install it from source](https://github.com/viticci/remctl/blob/main/docs/raycast.md#install-from-source).

**Fixes**

- **No more "Capability Host is busy" when many commands run at once.** RemCTL now waits up to 30 seconds for a free slot and sends the request again. That's safe for writes too, because the refused request never ran. The host's queue of waiting connections also grew from 16 to 128.
- **Setting or clearing a time alarm keeps the location alarm.** `edit --alarm` and MCP `update_reminder` with `alarm` used to replace every alarm, including a location alarm.
- **`--json` reports an unreadable Reminders database as a JSON error** with the code `reminders_store_unavailable`, instead of plain text.
- **Private list writes accept `--color gray` and `--color teal`.** Both failed with "Couldn't communicate with a helper application".
- **A plain `./install.sh` works again with the `/bin/bash` that comes with macOS (#88).** Without any options, it stopped with "ORIGINAL_ARGS[@]: unbound variable" before downloading anything.
- **Project MCP setups work for everyone who opens the project (#89).** `remctl mcp install --client claude-code --scope project` used to write your home folder and RemCTL's current Python into the project's shared `.mcp.json`. It now writes `/bin/sh -c 'PATH="$HOME/bin:$HOME/.local/bin:$PATH" exec remctl mcp'`. `remctl mcp config --format project-json` and `--format project-toml` print the same entry for `.mcp.json` and Codex's `.codex/config.toml`. `doctor` now accepts this form, `"$HOME/bin/remctl"` under `sh -c`, and `${HOME}` in a Claude Code `.mcp.json`.
- **`doctor` tells you to open Reminders to finish the Automation check (#90).** macOS lets the Capability Host check Automation access only while Reminders is open, so the old advice to wait never worked after a restart or an upgrade. Opening Reminders once (`open -g -a Reminders`) clears the warning, and it stays clear after Reminders quits.

Thanks to @alessionossa for #88, #89, and #90.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and this release uses the same protected Python as 2.7.3, so updating from the 2.7.2 or 2.7.3 download doesn't ask for your administrator password. AI apps that had RemCTL open keep running the old version until you quit and reopen them or start a new session.
