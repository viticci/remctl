# RemCTL 2.9.0

RemCTL 2.9.0 adds links to lists, so a script, a widget, or an AI app can open a list in Reminders as it already could with a reminder.

**New**

- **Lists have links.** Every list in RemCTL's JSON and MCP results now has two new fields. `deepLink` opens the list in Reminders, and `infoLink` opens its List Info sheet, with the name, color, and icon. Groups and smart lists don't have them, because no working link to them is known.
- **`remctl list-link Work`** prints both links. It also works with `--list-id` and `--json`, through the MCP `run` tool, and as a List Link form in the Codex workspace. `remctl link --list` still prints one link for each reminder in a list.

**Changes**

- When an MCP result is too long for one answer, RemCTL leaves out the links on lists before it cuts any rows, so the new fields never cost you a list.

Apple doesn't document these links, so a future macOS or iOS update could change them. The [Links section](https://github.com/viticci/remctl/blob/main/docs/commands.md#links) of the command guide lists the known ones.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.8.1 doesn't ask for your administrator password. AI apps that had RemCTL open keep running the old version until you quit and reopen them or start a new session.
