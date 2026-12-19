# RemCTL 2.10.0

RemCTL 2.10.0 has a new icon, brings back RemCTL's tools in Codex chats, gives Codex links to every view in the Reminders workspace, and lets scripts update RemCTL without a password prompt.

**New**

- **A new icon.** Three reminders in pixel art, matching NotesCTL, MailCTL, and PhotoCTL. It's in the Capability Host, the permissions window, the MCP server, the Codex and Claude Code plugins, and the Raycast extension.
- **Workspace links in Codex.** When you ask to see reminders, Codex replies with a link instead of opening another Reminders tab each time ([#93](https://github.com/viticci/remctl/issues/93)). A link switches the open workspace to its page. Links open Today, Scheduled, Flagged, All, Completed, Assigned to Me, Urgent, Overdue, Recently Deleted, any list or smart list, or one reminder. Lists and smart lists have **Copy list link** on their menus.
- **Comments and page tools in Codex.** **Comment…** on a reminder's menu sends Codex your comment with a screenshot and the reminder's ID. An open workspace also lets Codex read what it shows, switch views, change the layout, and select reminders. These tools change only what you see.
- **Unattended updates** ([#94](https://github.com/viticci/remctl/issues/94)). `./install.sh --non-interactive` never prompts or runs `sudo`. If an update would need your password, it stops before changing anything and exits with status 77. `--release 2.10.0` installs that exact release, and `--dry-run` says whether the real install would ask for a password. See [Unattended updates](https://github.com/viticci/remctl/blob/main/docs/installation.md#unattended-updates).

**Changes**

- The MCP commands match NotesCTL, MailCTL, and PhotoCTL: `remctl mcp install codex claude-code` takes app names directly, and `remctl mcp uninstall` disconnects them. Apps are now connected with `remctl mcp serve`. Existing connections keep working.

**Fixes**

- Codex chats get RemCTL's tools again. Codex hides a plugin's tools once they pass a size limit it shares with other plugins, such as NotesCTL, so chats often had none. RemCTL's tools now take about half the space.
- Apps built on an MCP library older than the 2025-11-25 revision list RemCTL's tools again.
- After an update, opening Reminders in Codex no longer shows "Couldn't display Reminders" until you restart Codex.
- `remctl mcp uninstall tailscale` works again.
- Installing a downloaded release no longer leaves a copy of its disk image in the Trash.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.9.0 doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation. AI apps that had RemCTL open keep running the old version until you quit and reopen them or start a new session.
