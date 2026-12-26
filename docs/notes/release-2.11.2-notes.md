# RemCTL 2.11.2

RemCTL 2.11.2 fixes six bugs found by an audit of the code.

**Raycast**

- Completed reminders start with the ones you completed most recently. If you had more than a page of completed reminders, the latest ones could be missing, both in the completed view and in Raycast AI's answers.
- Libraries with more than 10,000 active reminders load in full. The rest used to be left out without a warning.

Both need the next update of the Raycast extension as well. If you run the extension from this repository, update it there.

**Codex and other AI apps**

- In the Codex plugin, the Smart List editor opens a filter that only excludes tags, instead of failing. A filter the visual editor can't show opens as JSON.
- `remctl mcp status` and `remctl mcp install` recognize a RemCTL server you added to Codex's `config.toml` by hand, however you wrote it. If the Codex plugin already provides the same connection, installing again removes the extra one.
- `remctl mcp config` prints settings Codex can read when RemCTL's folder has an emoji in its name.

**Workspace requests**

- Asking `remctl workspace` for a page of zero reminders is an error. It used to return the same position forever.

This release also removes about 900 lines of repeated test setup and unused code. The commands, options, and tools are the same.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
