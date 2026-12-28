# RemCTL 2.13.0

- **Choose the port for your other devices.** If port 443 is already taken on your tailnet, run `remctl mcp install tailscale --https-port 8443`, or pick any other port. RemCTL remembers it, so updates keep it. If you move an existing setup, change the address in your apps on the other devices. ([#101](https://github.com/viticci/remctl/issues/101))
- **Install from an account that isn't an administrator.** The installer used to stop with "not in the sudoers file". macOS now asks for an administrator's name and password, once. ([#100](https://github.com/viticci/remctl/issues/100))
- **MCP Events follow the final specification.** RemCTL now advertises them where the final spec (SEP-3415) says to, and clients written for the earlier draft keep working. ([#99](https://github.com/viticci/remctl/issues/99))
- **If you already use event webhooks:** when your receiver answers `410 Gone`, RemCTL now drops only that one event and keeps sending the next ones. Before, it stopped the whole subscription. To stop a subscription, unsubscribe. Subscriptions you already have keep working after the update.
- **Fixes.** Setting up Tailscale access no longer replaces another tool's address, and it refuses a port that Tailscale Funnel makes public.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants, and updating from 2.10.1 or later doesn't ask for an administrator's password. If you use the Codex plugin, run `codex plugin add remctl@remctl-local` afterwards and start a new conversation.
