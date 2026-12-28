# Installation

RemCTL installs four things:

- The `remctl` command, in `~/.local/bin`, with the files it runs in `~/Library/Application Support/RemCTL/Client`.
- **RemCTL Capability Host**, a signed app in `~/Applications` that holds the macOS permissions and runs every command that touches Reminders.
- A background service (a LaunchAgent) that starts the host when you log in.
- A private copy of Python under `/Library/RemCTL`, which only the host and the CLI use.

Both install routes produce the same result. The difference that matters is who signs the app: MacStories for the download, or a certificate on your Mac for your own build.

## Requirements

- macOS 14 or later, with iCloud Reminders turned on.
- An administrator's password, once, to install the protected Python. [On a standard account](#standard-accounts), macOS asks for an administrator's name and password.
- For your own build only: Apple's free Command Line Tools (`xcode-select --install`).

You don't need an Apple account, a developer membership, Homebrew, or your own Python.

### Standard accounts

You can install RemCTL from an account that isn't an administrator, for that account only. The protected Python needs an administrator, so the first time macOS shows a dialog for an administrator's name and password. It names `osascript`, the macOS tool that opens it. macOS handles the password, and RemCTL never sees it.

The dialog needs the Mac's own screen. Over SSH, or if you cancel it, the installer changes nothing and says so. Later updates only ask again when a release brings a new Python.

### Renamed iCloud accounts

Renaming an iCloud account does not change where RemCTL can write. The signed host reads macOS account records and matches EventKit sources by stable account ID, including accounts nested under iCloud. It does not depend on the account's display name or need another permission.

If those records cannot be read, the existing iCloud-name fallback remains. A renamed account may then be refused; use `remctl doctor --for-agent` to check the host's access. Other account providers identified by macOS remain excluded even if their names contain “iCloud.”

## Download

Download `RemCTL-arm64.dmg` from [Releases](https://github.com/viticci/remctl/releases), open it, and double-click 'Install RemCTL'. macOS asks whether to open an app downloaded from the internet; click Open, and Terminal runs the installer. The download is for Macs with Apple silicon. On an Intel Mac, [build it yourself](#build-it-yourself); that route is designed for Intel too, but it hasn't been tested on one yet.

The installer copies 'RemCTL Capability Host' to `~/Applications` and starts it in the background. You don't open it yourself: it's the app that holds RemCTL's permissions. macOS shows a notice that software from "Federico Viticci" can run in the background; that's the host, and it's expected. When the installer finishes, you can eject the disk image and delete it.

If macOS says 'Install RemCTL.command' can't be opened, you have the 2.0.0 or 2.0.1 disk image. Download the latest release, or run `bash "/Volumes/RemCTL/Install RemCTL.command"` in Terminal.

From a checkout, this does the same thing:

```bash
./install.sh --bootstrap
```

The installer downloads the disk image for your Mac and copies the app into a private temporary folder; every later step uses only that copy. Before it installs anything, it checks the copy's full signature, confirms it was signed with the MacStories Developer ID, and asks Gatekeeper to accept it. If any of that fails, it stops. It never falls back to an unsigned build.

To install an app you already downloaded:

```bash
./install.sh --prebuilt '/path/to/RemCTL Capability Host.app' --bootstrap
```

## Build it yourself

```bash
xcode-select --install      # once, if you don't have the Command Line Tools
./install.sh --from-source --bootstrap
```

This one command downloads a pinned, checksum-verified Python, compiles the host and helpers, signs them, and installs the result. Build output goes in `.build/`; `--build-output DIRECTORY` picks another folder.

The first build creates a signing certificate without contacting Apple. It lives in `~/Library/Application Support/RemCTL Signing`, in its own keychain with owner-only files. RemCTL temporarily adds it to your keychain search list while signing, then restores the original list, including if signing fails or is interrupted. Concurrent RemCTL builds serialize this step with a per-user lock. **Keep this folder.** macOS ties your permissions to the certificate, so every future build must use the same one. If you lose it, you'll need to grant permissions again. Uninstalling RemCTL leaves it alone.

A few options for special cases:

- `REMCTL_CODESIGN_IDENTITY` signs with a certificate you already have.
- `REMCTL_SIGNING_DIRECTORY` keeps the RemCTL certificate somewhere else.
- `--prebuilt APP --allow-local-build` installs a local build you made separately. It still requires a real certificate signature; ad-hoc signatures are refused.

## Onboarding

`--bootstrap` creates RemCTL's config and, in an interactive Terminal window, goes straight into onboarding. First it asks whether to [add `remctl` to Terminal's PATH](#path-and-shell-completion), if Terminal wouldn't find it. If input or output is redirected, it prints the command to run later instead. You can always start (or resume) onboarding with:

```bash
remctl onboard
```

Onboarding explains each step, asks before changing anything, and skips what's already done.

1. **macOS permissions.** The host needs three: Reminders and Automation (both standard macOS prompts), and Full Disk Access, which has no prompt. If Full Disk Access is missing, RemCTL opens a helper that shows the exact app to add. See [Permissions](#permissions).
2. **Health check.** RemCTL confirms the host is ready and reads today's reminders.
3. **AI apps.** RemCTL checks the Claude Code command, the Codex app or command, Claude Desktop, Antigravity, and existing MCP connections. An enabled [Codex plugin](desktop-plugin.md) is reported as connected even without the `codex` command. If only the Codex app is installed, onboarding directs you to its plugin settings. ChatGPT is outside this automatic setup step. See [the MCP guide](mcp.md) for the supported connection routes.
4. **Other devices.** Only if Tailscale is installed: RemCTL offers to serve its tools to your other devices over your tailnet. The default answer is no.

`--no-mcp` skips steps 3 and 4, and `--no-tailscale` skips step 4. `--json` runs the permission checks and reports everything without asking questions.

You can press Ctrl-C at any point. RemCTL stays installed, and setup ends with a command to try.

If you skip onboarding, the first data command you run (say, `remctl today`) runs step 1 for you. `REMCTL_SKIP_ONBOARD=1` turns that off.

## Permissions

The Capability Host is the only app that needs permissions. The terminal, scripts, AI apps, and the MCP server all go through it over a socket only your user account can reach. Don't grant Reminders, Automation, or Full Disk Access to Terminal, Python, Codex, Claude, Antigravity, Gemini, or Hermes; they don't need it.

`remctl doctor` checks everything. For scripts and agents, `remctl doctor --for-agent --json` reports two things: `access.direct` (what the current process could do by itself) and `access.effective` (what RemCTL can do through the host). Only `access.effective` matters. A blocked direct result is normal.

### Full Disk Access by hand

If the helper didn't open, or you closed it:

```bash
remctl permissions full-disk-access
```

The helper opens System Settings → Privacy & Security → Full Disk Access and shows the exact app. On macOS 27.3 and later, System Settings stops at Privacy & Security, so click Full Disk Access yourself. Click `+`, then either drag the app from the helper into the file picker, or press Command-Shift-G, paste the path (`~/Applications/RemCTL Capability Host.app` for a default install), press Return, and click 'Open'. If macOS asks, pick 'Bypass System Protections', not 'Choose Folders' ([why](../README.md#why-choose-folders-doesnt-work)). Then restart the host so it picks up the change:

```bash
launchctl kickstart -k "gui/$(id -u)/net.macstories.remctl.capability-host"
remctl doctor
```

Only Full Disk Access needs a restart. Reminders and Automation take effect right away.

The helper accepts the notarized download and a host you built with `./install.sh --from-source`, which is signed with the local certificate the installer keeps. It refuses an ad-hoc or unsigned host. In that case, add the app by hand with the steps above, then restart the host.

### Contacts (optional)

`--messaging-contact` sets When Messaging a Person from a phone number or email address without any extra permission. To give it a person's name instead, allow Contacts once:

```bash
remctl permissions contacts
```

The host shows a RemCTL Permissions window. Click Continue, and macOS asks whether RemCTL Capability Host may access your contacts. RemCTL reads only the matching person's phone numbers and email addresses, and only when you set When Messaging a Person by name. Onboarding doesn't ask for it, and `doctor` reports it without a warning. To turn it off, use System Settings → Privacy & Security → Contacts.

### Automation right after a restart

A host that just started reports Automation as `unknown` until its first check, and as `targetNotRunning` while the Reminders app is closed, because macOS answers that check only while Reminders is open. `doctor` waits up to three seconds, then reports a state it still can't read as a warning, not a failure: reads and writes work in the meantime. `unknown` clears on its own within seconds. For `targetNotRunning`, open Reminders once (`open -g -a Reminders`): the host checks within seconds and keeps the answer, so Reminders doesn't need to stay open. After a restart or an upgrade nothing opens Reminders for you, so the warning stays until you do. A refused grant is still a failure. Flagging (`flag`, `unflag`, `add --flag`) writes through ReminderKit first, without opening Reminders, and uses Automation only when the private helper is unavailable or its write fails. A few other writes still fall back to Automation in rare cases.

### The host keeps restarting

Before 2.4.0, a Capability Host that crashed could leave its background broker running. Every new host then found the socket in use, quit with "already running", and launchd restarted it in a loop: reads kept working, but `doctor` reported the private protocol as unavailable. From 2.4.0, the broker stops with its host, and a starting host stops a leftover broker it can identify, then takes over. The 2.4.0 installer does the same before it replaces the old host, so upgrading clears a broker left by an older version.

### Reading without Full Disk Access

`show`, `search`, `today`, and `upcoming` accept `--via-eventkit`, a read-only path that doesn't need Full Disk Access. RemCTL never picks it automatically. It returns `eventKitId` values instead of RemCTL's numeric ids, and it has no sections, tags, private metadata, or table output. It's meant for recovery, not everyday use.

## Upgrading

`git pull` only updates your checkout; the installed copy updates when you run the installer. Find your current setup below (`remctl --version` tells you the version).

| You have | Do this |
| --- | --- |
| RemCTL 2.0 from the download | Download the new release and open 'Install RemCTL' again, or run `./install.sh` from a checkout. |
| RemCTL 2.0 you built yourself | `git pull`, then `./install.sh --from-source`. |
| A 2.0 prerelease installed from `main` with your own Apple Development certificate | `git pull`, then `./install.sh --from-source`. |
| RemCTL 1.7.1 | See [Upgrading from 1.7.1](#upgrading-from-171). |
| RemCTL 1.7.0 or older | See [Upgrading from older versions](#upgrading-from-older-versions). |

Then check it:

```bash
hash -r
remctl --version
remctl doctor
```

An update that keeps the same signature keeps your permissions, so you only need `remctl onboard` again if `doctor` reports a problem. The prerelease row works because `--from-source` reuses the certificate your earlier install recorded. If you installed with a custom prefix, use the same one again (for example, `PREFIX="$HOME/.local" ./install.sh --from-source`).

After an upgrade:

- AI apps that already had RemCTL open keep running the old code until they reconnect or you start a new session.
- Upgrading from 2.11.4 or earlier moves the commands from `~/bin` to `~/.local/bin`. The old paths keep working; see [Where things go](#where-things-go).
- Upgrading from 2.7.2 or earlier moves RemCTL's files out of `~/bin`. AI apps that had RemCTL open still run its tools, but can't load its reminder cards until you quit and reopen them.
- If the Tailscale endpoint is running, the installer restarts it and checks that it's healthy. If that fails, run `remctl mcp status` and repair it with `remctl mcp install tailscale`.
- Codex plugin users should refresh the plugin. See [Updating the plugin](desktop-plugin.md#update).

### Unattended updates

A scheduled job can update RemCTL from a checkout with nobody at the keyboard:

```bash
./install.sh --non-interactive --release 2.13.0
```

- `--non-interactive` never prompts and never runs `sudo`. The only step that can need a password is installing a protected Python that the Mac doesn't have yet. Releases often share one, so most updates need none. When an update does need one, the installer stops before changing anything and exits with status 77. Run the installer once in Terminal to enter the password. It also stops, instead of asking, when an older install's files need confirming, and it skips `--bootstrap`'s onboarding.
- `--dry-run --non-interactive` answers the same question without installing: status 0 means the update needs no password, and 77 means it does. A plain `--dry-run` says which it is and exits 0.
- `--release VERSION` downloads exactly that release instead of the latest, so the job installs the version you reviewed. With `--prebuilt`, it checks that the app is that version instead.

Any other nonzero status is a failure. The installer restores the previous version when an install fails, so a failed run never leaves RemCTL half-installed.

### Upgrading from 1.7.1

RemCTL 1.7.1 had no Capability Host and didn't record which files it installed. The installer recognizes the exact files 1.7.1 shipped and asks before replacing them. Open 'Install RemCTL' from the download, or run this from your checkout:

```bash
git pull
./install.sh --from-source --bootstrap
```

Answer yes when it asks to upgrade 1.7.1, and use the same prefix as your old install. If you changed any of those files, the installer can't verify them, so it lists them and offers to move them to the Trash instead. Your settings in `~/.config/remctl` stay either way. Without a terminal to answer in, for example from a script, add `--adopt-existing-install` to upgrade an exact 1.7.1.

Because the host is new, onboarding asks for permissions once. You can remove the Reminders and Full Disk Access grants you gave Terminal for 1.x afterwards; RemCTL doesn't use them anymore.

### Upgrading from older versions

Remove the old version with its own uninstaller before pulling, then install as new:

```bash
./uninstall.sh --keep-config
git pull
./install.sh --from-source --bootstrap
```

### Switching between the download and your own build

The download and your own build are signed by different certificates, and macOS treats them as different apps. The installer refuses to switch unless you ask:

```bash
./install.sh --migrate-signing                 # to the download
./install.sh --from-source --migrate-signing   # to your own build
```

Reminders and Automation prompt again during onboarding. Full Disk Access usually needs a manual fix, because macOS can keep the old app's entry (with the same name and the switch still on) and ignore the new one:

1. Open System Settings → Privacy & Security → Full Disk Access.
2. Select 'RemCTL Capability Host' and remove it with `−`.
3. Click `+`, add the exact app shown by `remctl permissions full-disk-access`, and turn it on.
4. Restart the host with the `launchctl kickstart` command above, then run `remctl doctor`.

If you use the Codex workspace, click 'Refresh' there once `doctor` passes.

### Repairing a broken install

Installing again is the repair. Your reminders live in Reminders and iCloud, not in RemCTL, so installing, reinstalling, or uninstalling never touches them. `--keep-config` keeps your settings too.

1. Download the latest release and open 'Install RemCTL', or run `./install.sh` from a checkout. If the protected Python under `/Library/RemCTL/Python` is missing, for example after moving to a new Mac, the installer asks for your password once and puts it back.
2. If the installer says some of RemCTL's files changed since it installed them, it lists them. In Terminal it offers to move them to the Trash and carry on. Without a terminal, move the listed files out of their folders yourself and run it again. Files that are already gone don't block it. Neither do an older RemCTL's files that it has no record of, such as those from a 1.x install with `PREFIX="$HOME/.local"`: the installer names them and leaves them where they are. Nothing uses them, so you can delete them.
3. Run `remctl doctor`.

To remove RemCTL instead, run the uninstaller from inside the app (see [Uninstall](#uninstall)). It works even when the protected Python is missing, because the app carries its own copy.

If you installed the download, don't switch to `./install.sh --from-source` to repair it: the download is signed with RemCTL's certificate, which your Mac doesn't have, so the build stops. To build from source anyway, see [Switching between the download and your own build](#switching-between-the-download-and-your-own-build).

## Where things go

| What | Default location |
| --- | --- |
| Commands (`remctl`, `rctl`, `reminders`) | `~/.local/bin` |
| Everything the commands run | `~/Library/Application Support/RemCTL/Client` |
| Capability Host | `~/Applications/RemCTL Capability Host.app` |
| Background service | `~/Library/LaunchAgents/net.macstories.remctl.capability-host.plist` |
| Socket | `~/Library/Application Support/RemCTL/capability-host.sock` |
| Settings | `~/.config/remctl` |
| Protected Python | `/Library/RemCTL/Python/<content-id>` |
| Build certificate | `~/Library/Application Support/RemCTL Signing` |

To choose another place, set `PREFIX`:

```bash
PREFIX="$HOME/Tools" ./install.sh --from-source --bootstrap
```

A custom prefix moves the commands (to `$PREFIX/bin`), the app, the socket, and the folder of files the commands run (`$PREFIX/Library/Application Support/RemCTL/Client`). The LaunchAgent stays in `~/Library/LaunchAgents`, because that's where macOS looks at login. For finer control, `REMCTL_BIN_DIR` and `REMCTL_APP_DIR` choose the commands folder and the app folder, and `REMCTL_LAUNCH_AGENT_DIR` the LaunchAgent's. The Codex and Claude Code plugins find `remctl` in `~/.local/bin` or `~/bin`; see [the plugin guide](desktop-plugin.md#custom-install-locations) for other locations.

An upgrade or reinstall that sets none of `PREFIX`, `REMCTL_BIN_DIR`, and `REMCTL_APP_DIR` keeps the installed RemCTL where it is, so the disk image's **Install RemCTL** upgrades a custom install instead of adding a second copy. The installer finds it through the background service, and the uninstaller does the same. Setting any of them installs to the place you name.

### The move from `~/bin`

Before 2.12.0, the commands went in `~/bin`. An upgrade moves them to `~/.local/bin`, the folder other command-line tools use, and you don't have to do anything:

- `~/bin/remctl`, `~/bin/rctl`, and `~/bin/reminders` become links to the command in `~/.local/bin`, so scripts, AI apps, and a PATH that name the old folder keep working. Names that weren't there aren't added.
- The move is one step. If anything fails, or you stop the installer, the previous RemCTL is back in `~/bin`.
- A folder you chose with `PREFIX` or `REMCTL_BIN_DIR` stays. Earlier versions didn't record whether you chose `~/bin` yourself, so it moves too. To keep the commands there, run `REMCTL_BIN_DIR="$HOME/bin" ./install.sh` once; later upgrades remember it.
- If `~/.local/bin/remctl` belongs to another tool, the installer stops before it changes anything. If only `rctl` or `reminders` does, that name stays with the other tool.
- If you can't write to `~/.local/bin`, the commands stay in `~/bin` until you can.

A new install creates nothing in `~/bin`, with one temporary exception: on a Mac with Raycast it adds a link at `~/bin/remctl`, because the extension in the Raycast Store only looks there. A later extension also looks in `~/.local/bin`. If you install Raycast after RemCTL and the extension can't find it, set **RemCTL Path** to `~/.local/bin/remctl` in the extension's preferences.

To go back to 2.11.4, run its installer. It keeps the commands in `~/.local/bin`, and the links in `~/bin` go on working. Uninstall first with the newer uninstaller, then install the older version, if you want the commands back in `~/bin`, if another tool owns `rctl` or `reminders`, or to go back further than 2.11.4:

```bash
./uninstall.sh --keep-config
```

A build of your own keeps its certificate, and with it the macOS permissions, because the certificate has its own folder that uninstalling leaves alone. If you signed with a certificate you chose, set `REMCTL_CODESIGN_IDENTITY` to it again after uninstalling.

### Earlier layouts

RemCTL 2.7.3 moved everything except the three commands out of the commands folder. `remctl` there is now a link to the client folder, and `rctl` and `reminders` still point at `remctl`. The first install of 2.7.3 or later moves an older install's files out of `~/bin` after checking them, as one step that's undone if anything fails. AI apps connected to `~/bin/remctl` keep working.

RemCTL 2.11.4 changed the host's LaunchAgent. An installer from before then doesn't recognize the new file and stops without changing anything, which is why going back further needs the uninstaller first.

Don't copy files by hand. That skips the signed host, the protected Python, the background service, and the socket.

### How the installer protects you

The installer builds and verifies a complete new copy before it replaces anything. It records every file it owns, and the commands folder it used, in `.remctl-install-manifest.json` in the client folder, refuses to overwrite files it doesn't recognize, and restores the previous version if anything fails, including starting the service. `--dry-run` builds and verifies without installing anything, and says whether the real install would ask for your password; it doesn't check macOS permissions.

The protected Python is part of the same protection. The host only runs a Python whose every file matches a signed manifest, is owned by the system, and can't be changed by your user account. If that exact copy is already installed, the installer reuses it without asking for your password. If it's missing, the installer asks for your password through `sudo`, or on a standard account through the macOS administrator dialog. RemCTL never sees or stores it. As root, a fixed script copies the app into a folder only root can open, checks the copy's signature, and runs only that copy. With `--non-interactive`, the installer stops there and exits with status 77. If it's damaged, the installer stops instead of asking. It never touches a system or Homebrew Python, and older copies stay in place for other installs that use them.

Maintainers can still point the legacy developer installer at an existing protected Python 3.13+ with `REMCTL_CAPABILITY_PYTHON`. It must be owned by root, not group- or world-writable, and have no ACLs. Normal installs don't need this. Some python.org installers leave the version folder group-writable; if the installer reports that, remove group write from that exact version tree (for example, `sudo chmod -R g-w /Library/Frameworks/Python.framework/Versions/3.13`) and check again after every Python update. Don't do this to Homebrew or other shared folders.

## PATH and shell completion

PATH is the list of folders where Terminal looks for commands. A new Mac's list doesn't include `~/.local/bin`, so typing `remctl` there gives "command not found", even though RemCTL is installed and works in your AI apps.

Guided setup checks for this and asks 'Add remctl to Terminal's PATH?'. If you say yes, it adds this line, under a comment naming RemCTL, to the file your login shell reads (`~/.zprofile` for zsh, the Mac's default):

```bash
export PATH="$PATH:$HOME/.local/bin"
```

Then open a new Terminal window. The folder goes last on purpose, so nothing in it can replace one of macOS's own commands. If you say no, setup changes nothing and prints the full path to type, plus the line to add later. It doesn't ask if `remctl` already works in your shell, for example through the link an upgrade left in `~/bin`.

To add it without the question, for example from a script, use `--add-to-path`:

```bash
./install.sh --add-to-path
```

Without that option or a yes, the installer never edits your shell's files, and `--non-interactive` never asks. bash and fish get the same treatment: in bash the line goes in the first of `~/.bash_profile`, `~/.bash_login`, and `~/.profile` that exists, and in fish in `~/.config/fish/conf.d/remctl.fish`. If you use a different commands folder, the line names that one.

If `remctl` still isn't found, type its full path followed by `doctor`, as in `~/.local/bin/remctl doctor`. It says what to add and where. `which remctl` shows which copy you're running.

The installer sets up shell completion (`--shell-completions none` skips it). To set it up again:

```bash
remctl setup --shell auto
```

For zsh, this installs `_remctl` under `~/.zsh/completions` and prints the two lines to add to `~/.zshrc`. `remctl doctor` warns (`completion_fpath`) if that folder isn't on your `fpath`. You can also load completion directly:

```bash
eval "$(remctl completion zsh)"
eval "$(remctl completion bash)"
remctl completion fish | source
```

## Uninstall

Disconnect AI apps and remove the Codex plugin first, because the plugin is served from inside the app:

```bash
remctl mcp uninstall
codex plugin remove remctl@remctl-local
codex plugin marketplace remove remctl-local
```

If you added RemCTL to the [Gemini app for Mac](mcp.md#gemini-app-for-mac), remove it there too; `remctl mcp uninstall` can't.

Then run the uninstaller from a checkout (`./uninstall.sh`) or from inside the installed app:

```bash
~/Applications/"RemCTL Capability Host.app"/Contents/Resources/Distribution/uninstall.sh
```

It checks that every file belongs to RemCTL before removing it. It stops the host and removes the app, the LaunchAgent, the socket, the CLI, the links an upgrade left in `~/bin`, and `~/.config/remctl`. `--keep-config` keeps your settings, and `--dry-run` shows the plan without changing anything. It leaves the protected Python and your build certificate in place, and it doesn't revoke macOS permissions.

If the installer added its line to your shell's profile, the uninstaller removes that line, unless something else is still in the commands folder. Other tools use `~/.local/bin` too, and removing the line would stop Terminal finding them.
