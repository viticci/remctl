# RemCTL 2.11.0

RemCTL 2.11.0 connects Google Antigravity to your reminders, and setup now handles Ctrl-C properly.

**Antigravity**

- Setup finds Antigravity and offers to connect it. If you already have RemCTL, run `remctl mcp install antigravity`. One connection covers the Antigravity app, its IDE, and the `agy` command.
- Installing again keeps what you set for RemCTL in Antigravity, such as tools you turned off. Your other servers stay as they are.
- If RemCTL is turned off in Antigravity, `remctl mcp status`, `remctl doctor`, and setup say so.
- `remctl mcp uninstall antigravity` removes only RemCTL's entry.

Thanks to @cclements, who built this for MailCTL ([mailctl#1](https://github.com/viticci/mailctl/pull/1)).

**Gemini app for Mac**

- The MCP guide has [steps for the Gemini app](https://github.com/viticci/remctl/blob/main/docs/mcp.md#gemini-app-for-mac), for accounts where Gemini offers local servers. Some accounts don't have that option.

**Fixes**

- Pressing Ctrl-C at 'Add remctl to Terminal's PATH?' counts as a no, and setup goes on. The installer used to stop there without saying how to use RemCTL.
- Pressing Ctrl-C while setup waits for a macOS permission no longer shows a Python error. Setup says that RemCTL is installed, how to finish later, and which command to try.

See the [MCP guide](https://github.com/viticci/remctl/blob/main/docs/mcp.md) and the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
