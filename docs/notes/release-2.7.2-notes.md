# RemCTL 2.7.2

RemCTL 2.7.2 fixes the reminders widget in dark Claude desktop, cleans up three older widget glitches, stops source builds from asking for your Mac password on every install, and brings a new icon.

**New**

- **A new icon.** RemCTL is now a smiling checkbox with a green check, in the same family as the other Capability Hosts. It's made in Icon Composer (`assets/RemCTL.icon`), and the app, MCP server, permissions window, and plugin icons are all exported from it.

**Fixes**

- **The widget no longer shows as a white box in dark Claude desktop (#85).** When an embedded page's color scheme differs from the page around it, the browser paints a solid background behind it. The widget declared its scheme below the page root, so the root stayed light and Claude's dark theme got a white box with unreadable text. The root now follows the host's theme, and before the host reports one, the system appearance. Verified in Claude desktop in both Dark and Light.
- **No more dark strip over the table's header row** in dark mode. The header had its own background, which no longer matched the widget's.
- **Links look like links again.** In hosts that open links for the widget, such as Claude desktop, a reminder's link showed as a full-width gray system button. It's a plain, left-aligned link again, and it still works from the keyboard.
- **The Rename field fits.** It ran under its Rename button. It now shrinks to fit narrow widgets, and the buttons move to the next line when there isn't room.
- **The widget follows the system again when a host stops reporting a theme**, instead of keeping the last one it was told.
- **Building from source asks for your password once, not on every install.** Each build signed its bundled Python again. No two signatures are alike, so every build got a new runtime ID and another copy under `/Library/RemCTL/Python`, which needs an administrator password to install. Builds now reuse one signed runtime per Python release and certificate, cached in `.build/downloads/runtimes`, so the ID changes only when Python or the certificate does. Two builds that start at the same time with an empty cache now share one runtime instead of one of them failing. Deleting the cache costs one more password prompt on the next install.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants. Restart Claude desktop, Claude Code, and Codex to pick up the new widget and plugin.
