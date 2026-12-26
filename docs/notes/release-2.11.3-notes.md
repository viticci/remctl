# RemCTL 2.11.3

RemCTL 2.11.3 fixes the installation from a browser download on macOS 27, and three smaller problems.

- **Install RemCTL** no longer brings up a second macOS question. With a RemCTL downloaded in a browser, macOS 27 also asked whether to open "RemCTL Capability Host" in the middle of the installation. Without an answer in about 30 seconds, the installation failed. An update went back to the previous version, and a new install had to be started again.
- The Codex plugin's completed view starts with the reminders you completed most recently. Raycast's completed view now does too, without an update of the extension.
- `remctl mcp config` prints Hermes settings that work when RemCTL's folder has an emoji in its name.

Known limit, not new in this version: if you use RemCTL from your other devices over Tailscale, those requests can time out while the Mac is very busy. They work again when the load drops.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
