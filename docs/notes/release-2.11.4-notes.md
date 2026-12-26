# RemCTL 2.11.4

RemCTL 2.11.4 makes RemCTL much faster on a busy Mac.

- macOS ran the Capability Host, the app that reads Reminders for every command, at a lower priority than ordinary apps. With many apps or builds running, each read could wait many seconds for a processor. It now runs at the priority of an app.
- The service for your other devices over Tailscale had the same problem, and its requests could time out. It is fixed too. Updating keeps its token, port, and address, so your devices stay connected.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for your administrator password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
