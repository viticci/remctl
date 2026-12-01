# RemCTL 2.7.3

RemCTL 2.7.3 cleans up `~/bin`, stops upgrades from adding a second copy of RemCTL beside a custom install, and fixes `doctor` for AI apps connected to a single project.

**Changes**

- **`~/bin` now holds only RemCTL's three commands (#86).** Until now the installer put about 30 files in `~/bin`: Python modules, native helpers, workspace pages, icons, completions, and its install record. They now live in `~/Library/Application Support/RemCTL/Client` (under `PREFIX` for a custom install). `remctl` in `~/bin` is a link to it, and `rctl` and `reminders` still point at `remctl`. The first 2.7.3 install checks each old file against its install record before it moves anything, and does the whole move as one step that's undone if anything fails. AI apps connected to `~/bin/remctl` keep working, and `doctor` still counts them as current. The uninstaller removes either layout.

**Fixes**

- **Upgrading keeps a custom install where it is (#86).** The disk image's **Install RemCTL** passes no location, so it always installed to `~/bin` and `~/Applications`, even when RemCTL lived somewhere else. That left two copies. When `PREFIX`, `REMCTL_BIN_DIR`, and `REMCTL_APP_DIR` aren't set, the installer and the uninstaller now find the installed RemCTL through its background service and its install record, and keep it in place.
- **`doctor` sees AI apps connected to one project (#87).** If you added RemCTL to one project only, `doctor` and `remctl mcp status` said it wasn't connected, and the suggested fix would have connected it everywhere. They now read each Claude Code project's `.mcp.json` and each trusted Codex project's `.codex/config.toml`. A project connection shows with its folder, for example `Claude Code (project: /path/to/project)`. When nothing is connected, the fix also names `--scope project` and `--scope local` for Claude Code, and the Codex project file.

Thanks to @alessionossa for #86 and #87.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and this release uses the same protected Python as 2.7.2, so updating from the 2.7.2 download doesn't ask for your administrator password. **After upgrading from 2.7.2 or earlier, quit and reopen Claude desktop, Codex, and any open Claude Code sessions.** Until you do, their RemCTL tools still work, but its reminder cards don't load, because those apps are still running the copy that read its files from `~/bin`.
