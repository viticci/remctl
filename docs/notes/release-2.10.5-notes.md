# RemCTL 2.10.5

RemCTL 2.10.5 fixes "command not found" after a new install.

On a new Mac, Terminal doesn't look for commands in `~/bin`, which is where RemCTL puts them. RemCTL was installed, and AI apps connected to it worked, but typing `remctl today` failed.

**Installer**

- Setup now asks 'Add remctl to Terminal's PATH?'. If you say yes, it adds one line to your shell's profile, such as `~/.zprofile`. Then open a new Terminal window and type `remctl today`. The folder goes at the end of PATH, so nothing in it can replace a macOS command.
- If you say no, nothing is edited. Setup ends with the full path to type, plus the line to add later.
- `./install.sh --add-to-path` adds the line without asking. `--non-interactive` never asks.
- The commands setup suggests along the way, such as `remctl mcp install`, use the full path until Terminal can find `remctl`. `remctl doctor` shows the exact line to add and the file it goes in.
- The uninstaller removes the line, unless other commands are still in the folder. MailCTL and PhotoCTL use `~/bin` too.

Already have RemCTL and get "command not found"? Install this version over it and say yes, or type `~/bin/remctl doctor` to see the line to add.

See the [installation guide](https://github.com/viticci/remctl/blob/main/docs/installation.md#path-and-shell-completion) and the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
