# RemCTL 2.10.4

RemCTL 2.10.4 fixes four bugs.

**Fixes**

- RemCTL now refuses a reminder title that is empty or only spaces. Before, `remctl add ""` and the MCP `create_reminder` tool reported a timeout but still created a blank reminder. A title of only spaces was accepted, and `remctl edit --title` could blank an existing reminder's title the same way.
- `remctl help` prints the same text as `remctl --help`. It used to say `help` was an unknown command.
- `remctl show` returns every reminder in a list or group. It used to stop at 500 without saying so, and with `--completed` that could hide reminders that were still active. The MCP `show_list` tool had the same limit. `remctl export` no longer stops at 10,000 reminders.
- `remctl import` keeps all-day reminders from a RemCTL export all-day. They used to come back due at midnight.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.3, 2.10.2, or 2.10.1 doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
