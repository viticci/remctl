# Changelog

## Unreleased

### Fixes

- The protected Python's links are now readable by every account, whatever the copy leaves them at. 2.13.0's links already were; this makes sure a future build can't install them at the administrator dialog's 0700, which standard accounts can't read.
- If Tailscale doesn't say what it serves, `remctl mcp install tailscale` stops and changes nothing, and uninstalling leaves `/remctl` alone. Before, RemCTL took no answer to mean nothing was shared, and could replace another tool's address. An address that points at RemCTL's default port no longer counts as RemCTL's when RemCTL uses another port.
- If you changed RemCTL's local port and a Tailscale repair then failed, RemCTL lost track of its own address: the next repair refused, and uninstalling left the address. It now remembers the address until the repair works.
- A shared folder at `/remctl/` on your tailnet now counts as taken. Tailscale stores a folder with a slash at the end and replaces it when `/remctl` is set, so `remctl mcp install tailscale` could replace it. Status and `remctl doctor` now say the address is served only when it reaches RemCTL's current port, not when something else is there.
- When an all-day reminder can't be created or edited, the error now gives remctl-bridge's own reason, such as "List VM Check is not in iCloud Reminders". Before, it said all-day dates need remctl-bridge, even with the bridge installed.

## 2.13.0 — 2026-12-28

### New

- Choose the port for your other devices. `remctl mcp install tailscale --https-port 8443` serves RemCTL on that Tailscale port instead of 443, and updates and repairs keep it. [How it works](docs/mcp.md#connect-your-other-devices-tailscale). Requested by @mattfusf ([#101](https://github.com/viticci/remctl/issues/101)).
- Install RemCTL from an account that isn't an administrator. The installer used `sudo`, which only accepts your own password, so it stopped with "not in the sudoers file". macOS now asks for an administrator's name and password. Thanks to @jimmcslim for the detailed report ([#100](https://github.com/viticci/remctl/issues/100)).
- RemCTL supports the final MCP Events extension (SEP-3415). It's advertised under `capabilities.extensions`, with the final error codes, delivery IDs and `Mcp-Name` check. Clients written for the draft, which read the top-level `events` key, work as before. Reported by @kevinwmerritt ([#99](https://github.com/viticci/remctl/issues/99)).

### Fixes

- A webhook receiver that answers `410 Gone` rejects that one event. RemCTL used to stop the whole subscription.
- `remctl mcp install tailscale` no longer replaces another tool's `/remctl` address, uninstalling no longer removes one, and setup refuses a port that Tailscale Funnel puts on the public internet. `remctl doctor` warns if Funnel is turned on for RemCTL's port later.
- When the installer needs an administrator, it now runs only a copy of the app that no other program of yours can change, after checking its signature again.

## 2.12.1 — 2026-12-26

### Fixes

- Old RemCTL files in the commands folder no longer block an update. If you once installed RemCTL 1.x with `PREFIX="$HOME/.local"`, some of its files could still be in `~/.local/bin`, and after 2.12.0 moved the commands there, the next update stopped. Files that RemCTL has no record of now stay where they are, and the installer and uninstaller name them. RemCTL doesn't use them, so you can delete them.
- The uninstaller's check that it can write to a folder before it removes anything now covers all of them: the shell completions, the settings folder and the folder that holds it, and a LaunchAgent in a custom folder. In 2.12.0, uninstalling could still stop halfway if one of those was read-only, or if its permissions kept you from opening it.
- Uninstalling no longer refuses because of a read-only commands folder whose `remctl` belongs to another tool. RemCTL has nothing to remove there.

## 2.12.0 — 2026-12-26

### Commands move to ~/.local/bin

- RemCTL installs `remctl`, `rctl`, and `reminders` in `~/.local/bin`, the folder other command-line tools use, instead of `~/bin`. Updating moves them, and you don't have to do anything: the old paths in `~/bin` become links, so your scripts, AI apps, and Terminal keep working. Any other folder you chose stays. RemCTL never recorded whether you chose `~/bin` yourself, so it moves in that case too, and the link keeps it working. [What moves, and how to go back](docs/installation.md#the-move-from-bin). Thanks to @alessionossa ([#98](https://github.com/viticci/remctl/issues/98)).
- Setup no longer offers to change Terminal's PATH when `remctl` already works there.
- `rctl` or `reminders` from another tool no longer stops the installation. That name stays with the other tool, and RemCTL's other commands are installed.

### Fixes

- Stopping the installer partway puts the previous version back every time. A request to quit that arrived just after the files were swapped could end as a success with backup files left behind, and those blocked the next update.
- An update that fails no longer leaves empty `.remctl-stage` folders behind when the previous version's service doesn't start again right away. The message now says how to start it.
- If you change one of RemCTL's files, an update offers to move your copy to the Trash. It now does that only once the new version is in place. Before, an update that then failed left the old commands without that file.
- The uninstaller checks that it can write to every folder it cleans up before it removes anything. It used to stop halfway.

## 2.11.4 — 2026-12-26

### Fixes

- RemCTL answers much faster on a busy Mac. macOS ran the Capability Host, and every command it runs, at a lower priority than ordinary apps, so each read could wait many seconds for a processor. It now runs at the priority of an app.
- The service for your other devices (`remctl mcp install tailscale`) ran as background work, which could make requests time out on a busy Mac. It now runs at the priority of an app too. Updating corrects an existing service and keeps its token, port, and address.

To go back to 2.11.3 or earlier, uninstall first with `./uninstall.sh --keep-config`. Those installers don't recognize the new service file and stop without changing anything.

## 2.11.3 — 2026-12-26

### Fixes

- **Install RemCTL** no longer brings up a second macOS question. With a RemCTL downloaded in a browser, macOS 27 also asked whether to open "RemCTL Capability Host" in the middle of the installation. Without an answer in about 30 seconds, the installation failed. An update went back to the previous version, and a new install had to be started again.
- The Codex plugin's completed view starts with the reminders you completed most recently, as Raycast's does. `remctl workspace` does the same when a request for completed reminders doesn't name an order, so Raycast's completed view is right without an update of the extension.
- `remctl mcp config` prints Hermes settings that work when RemCTL's folder has an emoji in its name.

## 2.11.2 — 2026-12-26

### Fixes

- Raycast's completed reminders start with the ones you completed most recently. In a library with more completed reminders than one page holds, RemCTL picked the page before sorting it, so the latest ones could be missing. The extension needs its next update for this too.
- The Raycast extension loads every active reminder. It stopped at 10,000 without saying so.
- In the Codex plugin, the Smart List editor opens a filter that only excludes tags, instead of failing. A filter the visual editor can't show opens as JSON.
- `remctl mcp status` and `remctl mcp install` recognize a RemCTL server in Codex's `config.toml` however its table is written, such as `[mcp_servers."remctl"]`. RemCTL used to miss it, and didn't remove it when the Codex plugin already provides the same connection.
- `remctl mcp config` prints TOML that Codex can read when RemCTL's path has an emoji in it.
- A workspace request for a page of zero reminders is refused. It used to point back at itself forever.

### Maintenance

- About 900 fewer lines of repeated test setup and unused code, with no change in behavior.

## 2.11.1 — 2026-12-25

### Fixes

- `remctl mcp status`, `remctl mcp install`, and setup no longer stop with a Python error on a Mac where only root can open `/usr/local/bin`. RemCTL 2.11.0 looks for Antigravity's `agy` command there, so it failed on those Macs unless `agy` was installed somewhere else. `remctl doctor` showed a warning for the same reason.

## 2.11.0 — 2026-12-25

### AI apps

- RemCTL connects Antigravity. Setup and `remctl mcp install` find it, and one entry covers the Antigravity app, its IDE, and the `agy` command. Installing again keeps what you set for RemCTL in Antigravity, such as tools you turned off. If RemCTL itself is turned off there, `remctl mcp status`, `remctl doctor`, and setup say so. Thanks to @cclements, who built this for MailCTL ([mailctl#1](https://github.com/viticci/mailctl/pull/1)).
- The MCP guide has [steps for the Gemini app for Mac](docs/mcp.md#gemini-app-for-mac), for accounts where Gemini offers local servers.

### Fixes

- Pressing Ctrl-C at 'Add remctl to Terminal's PATH?' counts as a no, and setup goes on. The installer used to stop there without saying how to use RemCTL, and it skipped guided setup.
- Pressing Ctrl-C while setup waits for a macOS permission no longer shows a Python error. Setup says that RemCTL is installed, how to finish later, and which command to try.

## 2.10.5 — 2026-12-23

### Installer

- Setup can make Terminal find `remctl`. On a new Mac, Terminal doesn't look in `~/bin`, where RemCTL puts its commands, so `remctl today` gave "command not found" even though RemCTL was installed. Setup now asks 'Add remctl to Terminal's PATH?' and, after a yes, adds one line to your shell's profile. The folder goes at the end of PATH, so nothing in it can replace a macOS command. `./install.sh --add-to-path` does the same without asking; without a yes or that option, the installer never edits your profile.
- Setup ends with a command that works when you type it: `remctl today` in a new Terminal window, or the full path if you said no, with the line to add later. The other commands setup suggests, such as `remctl mcp install`, use the full path too until Terminal can find `remctl`.
- `remctl doctor` shows the exact line to add and the file it goes in, instead of only naming the folder.
- The uninstaller removes that line, unless other commands are still in the folder. MailCTL and PhotoCTL use `~/bin` too.

## 2.10.4 — 2026-12-21

### Fixes

- RemCTL refuses a reminder title that is empty or only spaces, before anything reaches Reminders. `remctl add ""` and the MCP `create_reminder` tool used to report a timeout but still create a blank reminder. A title of only spaces was accepted when adding, and `remctl edit --title` could blank an existing reminder's title the same way.
- `remctl help` prints the same text as `remctl --help`, instead of saying `help` is an unknown command.
- `remctl show` returns every reminder in a list or group. It used to stop at 500 without saying so, and with `--completed` that could hide reminders that were still active. `remctl export` no longer stops at 10,000.
- `remctl import` keeps all-day reminders from an export all-day. They used to come back due at midnight.

## 2.10.3 — 2026-12-21

### Fixes

- On macOS 27.3, the Full Disk Access guidance now tells you to pick 'Bypass System Protections', not 'Choose Folders'. A folder grant can't reach the Reminders store, because macOS treats Reminders' group container as app data that only Full Disk Access covers. The helper also stops claiming it opened Full Disk Access: on 27.3 the settings link lands one level up, on Privacy & Security. When the host is running without Full Disk Access, `remctl doctor` now gives the host's own fix instead of saying the host is unavailable. The README explains [why 'Choose Folders' doesn't work](README.md#why-choose-folders-doesnt-work). Thanks to @Howling-Dog ([#97](https://github.com/viticci/remctl/issues/97)).

## 2.10.2 — 2026-12-20

### Fixes

- `show <group> --json` reports `list` as the list's name, as `show <list> --json` does. It used to be an object for groups, so a script that read `.list` as text broke when given a group name. The list's `id`, `objectUUID`, and links moved to a new `listDetails` field. Thanks to @Sub-lime-time ([#95](https://github.com/viticci/remctl/issues/95)).
- `remctl doctor` no longer says "Capability Host: not ready" when the host works and only Automation is unverified, which happens whenever Reminders is closed. The line now says `ready; Automation not verified`, matching the checks below it. Thanks to @Sub-lime-time ([#96](https://github.com/viticci/remctl/issues/96)).

## 2.10.1 — 2026-12-20

### Installer

- Closing the Terminal window while an update says "Starting and verifying capability host…" now puts the previous version back. Before, the update stopped halfway: `rctl` and `reminders` were missing, and leftover `*.remctl-transaction-backup` files blocked every later install and uninstall.
- If an earlier install left those files, the installer and uninstaller now print one command that moves them all to the Trash. Paste it in Terminal, then run the installer again.

## 2.10.0 — 2026-12-19

### Icon

- A new RemCTL icon: three reminders in pixel art, matching NotesCTL, MailCTL, and PhotoCTL. It replaces the smiling checkbox in the Capability Host, the permissions window, the MCP server, the Codex and Claude Code plugins, the Codex workspace, and the Raycast extension. `assets/remctl.icns` now has every size up to 1024 px, so the Dock icon is sharp on Retina displays.

### MCP

- The MCP commands match NotesCTL, MailCTL, and PhotoCTL. `remctl mcp install` takes app names directly, as in `remctl mcp install codex claude-code`, and `remctl mcp uninstall` disconnects them; `--client` and `remove` still work. Apps are now connected with `remctl mcp serve`. Plain `remctl mcp` still serves when an app launches it, so existing connections keep working, and in Terminal it shows connection status.
- `remctl mcp uninstall tailscale` works again instead of stopping with an error, and `uninstall` now reports apps as disconnected rather than connected.
- Apps built on an MCP library older than the 2025-11-25 revision can connect again. RemCTL sent its icon to every app, and those libraries rejected the reply and listed no tools. It now sends the icon only to apps that speak 2025-11-25 or later.

### Codex plugin

- Codex no longer opens a new Reminders tab each time you ask to see reminders. It replies with a workspace link instead, and a link switches the open workspace to that page rather than opening another tab. The agent had no way to close the tabs it opened. Thanks to the reporter of [#93](https://github.com/viticci/remctl/issues/93).
- Lists and smart lists have workspace links, as reminders already did: **Copy list link** on their menus, and **Copy link to this view** in the command palette. Links can also open Scheduled, Flagged, All, Completed, Assigned to Me, Urgent, Overdue, and Recently Deleted.
- The workspace page's title names the view it shows.
- **Comment…** on a reminder's menu uses Codex's annotations: point at the reminder, write a comment, and Codex gets it with a screenshot and the reminder's ID.
- An open workspace gives Codex four WebMCP tools, from the chat box on the Reminders page: read what the page shows, switch views, change the layout, and select reminders. They change only what you see, and reminder text they return is marked as untrusted.
- A workspace link opens its page even when the workspace wasn't open yet. Before, the page could land on Today instead.
- A theme or window change no longer sends the workspace back to the page a link opened.
- After an update, opening Reminders from the sidebar no longer shows "Couldn't display Reminders" until you restart Codex. A running Codex can keep asking for the previous build's page, and the new server now answers with its own.
- Codex chats now get RemCTL's tools. Codex hides a plugin's tools once they pass a size limit it shares with other plugins such as NotesCTL, so chats often had none, and the agent guessed list IDs from memory. In Codex the server now sends one short sentence of instructions and leaves the rest to the plugin's skill, and the longest tool descriptions are shorter. Together the tools take about half the space they did.
- Updated `@openai/mcp-extensions` to 0.3.0.

### Installer

- Unattended updates (#94). `--non-interactive` never prompts or runs `sudo`: if the release's protected Python is new to the Mac and needs a password, the installer stops before changing anything and exits with status 77. `--dry-run` now says whether the real install would ask for a password, and with `--non-interactive` it exits 77 when it would. `--release 2.9.0` downloads that exact release instead of the latest, and with `--prebuilt` it checks the app's version. See [Unattended updates](docs/installation.md#unattended-updates).
- Installing a downloaded release no longer leaves a copy of its disk image, about 40 MB, in the Trash.

## 2.9.0 — 2026-12-15

### New

- Lists have links, as reminders already did. `deepLink` opens a list in Reminders, and `infoLink` opens its List Info sheet with the name, color, and icon. Both are in `lists`, `list-info`, `groups`, `group-info`, and every other JSON result that returns a list, including the MCP tools `lists` and `get_list`. Standard and Groceries lists have them; groups and smart lists don't, because no working link to them is known. Apple doesn't document these links. The [Links section](docs/commands.md#links) lists the known ones.
- `remctl list-link NAME` (or `--list-id ID`) prints a list's two links. It also works through the MCP `run` tool and as a List Link form in the Codex workspace. `remctl link --list` still prints one link for each reminder in the list.

### Changes

- When an MCP result is over the 48 kB limit, RemCTL now leaves out the links on lists before it cuts any rows, so the new fields never cost you a list.
- The EventKit helper accepts a list link ending in `/contents` or `/details` as a list identifier, as it already did for a link without an ending.

## 2.8.1 — 2026-12-11

### Fixes

- The Capability Host now carries the calendars entitlement (`com.apple.security.personal-information.calendars`), which macOS can require before it shows the Reminders permission prompt. The download's host runs with macOS's hardened runtime, and on some Macs guided setup waited at "Waiting for macOS" while the host never appeared under Reminders in Privacy & Security; the system log said this entitlement was missing. The host, its EventKit helper, and its ReminderKit helper now carry it. Macs that already granted Reminders access weren't affected. Thanks to the reporter of [#92](https://github.com/viticci/remctl/issues/92).
- RemCTL's bundled Python no longer includes pip. pip 26.2.1 came with its own list of trusted certificate authorities, which still included the compromised eMudhra emSign ECC Root CA G3. RemCTL never uses pip, so the build now removes it, along with the copy of pip that Python keeps for `ensurepip`. Because the protected Python changes, installing this update asks for your administrator password once. Thanks to the reporter of [#91](https://github.com/viticci/remctl/issues/91).

### Raycast

- The Raycast extension is in the Raycast Store: [www.raycast.com/viticci/remctl](https://www.raycast.com/viticci/remctl). It was approved on 2026-12-03, with these fixes from the Store review ([raycast/extensions#34299](https://github.com/raycast/extensions/pull/34299)). They're only in `raycast/`, which the RemCTL download doesn't include; the Store version already has them.
  - A failed read now shows an error, with Try Again, instead of an empty list.
  - Switching lists while one is loading no longer shows the previous list's reminders.
  - Forms for sections, groups, templates, smart lists, and subtasks stay open with what you typed when a save fails.
  - With Reminders Features off, the edit form hides tag and link edits it can't save.
  - Exporting a list keeps an earlier export of it ("Groceries 2.csv").
  - Long selected text keeps its ending in the notes.
  - The reminder AI tools can use Reminders Features even when the preference is off, as the README says.
  - The AI is told when results were shortened.

## 2.8.0 — 2026-12-02

### New

- A native Raycast extension, in `raycast/`. It has commands for Today, Upcoming, Flagged, search, lists, adding and quick-adding reminders, a menu bar item, Recently Deleted, and templates, and covers every RemCTL write. Raycast AI gets 27 RemCTL tools that ask before every change, and `@` mentions for reminders and lists. Every command reads one shared RemCTL snapshot, so views open from cache and refresh in the background. When RemCTL is missing or not set up, commands open a setup screen with the next step instead of an error. It's now in the [Raycast Store](https://www.raycast.com/viticci/remctl); you can also [install it from source](docs/raycast.md#install-from-source). See `raycast/README.md`.

### Fixes

- Commands no longer fail with "Capability Host is busy" when many run at once. The Capability Host serves 16 clients at a time and refuses the next one before reading its request, so RemCTL now waits for a free slot and sends the request again, for up to 30 seconds. That's safe for writes too, because nothing ran. A refused write could also report "connection ended after the request was sent", meaning its outcome was unknown, when the refusal arrived while the request was still being sent; RemCTL now reads the refusal in that case too. A burst of more than 16 could also fail with "Connection refused", because the host's queue of waiting connections held only 16; it now holds 128, the macOS limit. On the M5 Ultra, 24 of 40 commands started at once failed before this change; now all 40 finish, in about 10 seconds, because the host works through commands in turn.

- Setting or clearing a time alarm no longer deletes a reminder's location alarm. `edit --alarm 15m` and `edit --alarm clear` replaced every alarm, location included, which the docs never said. They now change time alarms only, and a location alarm stays until a new location replaces it. MCP `update_reminder` with `alarm` had the same problem and is fixed too.
- With `--json`, a read that can't open the Reminders database (usually because the Capability Host lacks Full Disk Access) now prints a JSON error with the code `reminders_store_unavailable`, like other errors, instead of plain text. The Raycast extension uses it to show setup steps.
- Private list writes accept `--color gray` and `--color teal`. `list-create --private` and `list-edit --private` with either name failed with "Couldn't communicate with a helper application", because Reminders refuses those two names from RemCTL's private helper. RemCTL now sends them as their hex values, as it already did for `cyan`, so the list gets the same color.
- A plain `./install.sh`, with no options, works again with the `/bin/bash` that comes with macOS. It stopped with "ORIGINAL_ARGS[@]: unbound variable" before downloading anything, because bash 3.2 treats an empty list as unset. Any option avoided it. (#88)
- `remctl mcp install --client claude-code --scope project` now writes a command that works for everyone who opens the project and installed RemCTL in the usual place: `/bin/sh -c 'PATH="$HOME/bin:$HOME/.local/bin:$PATH" exec remctl mcp'`, which finds RemCTL in either commands folder the installer offers. It used to write your home folder and RemCTL's current Python build into the project's shared `.mcp.json`, so it worked only for you, and only until RemCTL's Python changed. `remctl mcp config --format project-json` and `--format project-toml` print the same entry for `.mcp.json` and Codex's `.codex/config.toml`. Doctor reads a `sh -c` command the way the shell runs it, and `${HOME}` in a Claude Code `.mcp.json`, so it accepts these portable forms instead of reporting "MCP connection points at a different RemCTL path". (#89)
- When Reminders isn't running, doctor now says to open it once (`open -g -a Reminders`). macOS lets the Capability Host check Automation access only while Reminders is open, so the old advice to wait for the host to verify it on its own never worked after a restart or an upgrade. (#90)

## 2.7.3 — 2026-12-01

### Changes

- `~/bin` now holds only RemCTL's three commands. Everything they run, the Python modules, native helpers, workspace files, icons, completions, and the install record, moved to `~/Library/Application Support/RemCTL/Client` (under `PREFIX` for a custom install). `remctl` in `~/bin` is a link to it, and `rctl` and `reminders` still point at `remctl`. The first install of 2.7.3 moves an older install's files out of `~/bin` after checking each one against its install record, as one step that's undone if anything fails, and removes the Python caches it left there. AI apps connected to `~/bin/remctl` keep working and stay current in `doctor`; newly connected apps get the client folder's path. The uninstaller removes either layout. AI apps that had RemCTL open during that first upgrade keep working, but their reminder cards don't load until you quit and reopen them, and the installer says so. Thanks to @alessionossa ([#86](https://github.com/viticci/remctl/issues/86)).

### Fixes

- Upgrading no longer adds a second copy of RemCTL in `~/bin` when it's installed somewhere else. The disk image's **Install RemCTL** passes no location, so it used the default. When `PREFIX`, `REMCTL_BIN_DIR`, and `REMCTL_APP_DIR` aren't set, the installer and the uninstaller now find the installed RemCTL through its background service and keep it where it is. Thanks to @alessionossa ([#86](https://github.com/viticci/remctl/issues/86)).
- `doctor` and `remctl mcp status` no longer say RemCTL isn't connected when you connected it to one project only. Besides the user-wide and local entries, they now read the `.mcp.json` of each project Claude Code lists in `~/.claude.json`, and the `.codex/config.toml` of each project Codex lists in its `config.toml`. Such a connection shows with its project, for example `Claude Code (project: /path/to/project)`, and if it goes stale, the fix names the file to update. When no connection is found, the fix no longer offers only a user-wide install: it also names `--scope project` and `--scope local` for Claude Code, and the Codex project file. Thanks to @alessionossa ([#87](https://github.com/viticci/remctl/issues/87)).

## 2.7.2 — 2026-12-01

### New

- A new RemCTL icon: a smiling checkbox with a green check, in the same family as the other Capability Hosts. It is made in Icon Composer (`assets/RemCTL.icon`); `assets/remctl.icns` and the PNG icons for the MCP server, the permissions window, and the plugin are exported from it.

### Fixes

- Building RemCTL from source no longer asks for your Mac password on every install. Each build signed its bundled Python again, and since no two signatures are alike, every build got a new runtime ID and another copy under `/Library/RemCTL/Python`. Builds now reuse one signed runtime per Python release and certificate (cached in `.build/downloads/runtimes`), so the ID changes only when Python or the certificate does. Deleting that cache costs one more password prompt on the next install. Two builds that start at once with an empty cache share one runtime instead of one of them failing.
- The reminders widget no longer shows as a white box in dark Claude desktop (#85). The browser paints a solid background behind an embedded page whose color scheme differs from the page around it, and the widget declared its scheme below the page root, so the root stayed light. The root now follows the host's theme. The table's header row also lost its own background, which showed as a darker strip in dark mode.
- In hosts that open links for the widget, such as Claude desktop, a reminder's link shows as a plain link again instead of a full-width gray button.
- The widget's Rename field no longer runs under its Rename button, and it narrows to fit small widgets.
- When a host stops reporting a theme, the widget follows the system appearance again instead of keeping the last theme.

## 2.7.1 — 2026-11-28

### New

- `--messaging-contact` takes a person's name or contact identifier, as well as phone numbers and email addresses: `edit 123 --private --messaging-contact "John Voorhees"`. RemCTL looks the name up in Contacts, needs exactly one matching contact, and uses all of that contact's phone numbers and emails. It resolves the name before writing anything, and a name with a comma, such as "Voorhees, John", stays one name. The result lists the matched contact. MCP `messaging_contact` takes names too.
- Contacts is a new, optional permission. `remctl permissions contacts` shows the Capability Host's RemCTL Permissions window, then the macOS prompt. Onboarding doesn't ask for it, `--json` only reports its state, and `doctor` reports it without a warning. Without it, a name fails with `contacts_access_required` and nothing changes; two or more matching contacts fail with `contact_ambiguous` and their identifiers.

### Fixes

- In the Codex workspace, 'Move to Section › None', dropping a card in the Others column, and clearing a reminder's section in the inspector failed, because they asked for a section named "none". They now use `no_section`, the same change as Reminders' own Move to Section › None.
- The Codex workspace's command-palette forms send `private: true` for the new fields (`set_url`, `clear_urls`, `no_section`, `smart_list`, `messaging_contact`, and their clearing options) and for `grocery`, `location_title`, and list changes, so they no longer fail with "needs private: true". The Section Create form shows its name field again when it offers a smart list.
- Shell completions offer the `permissions` topics, `full-disk-access` and `contacts`.
- The splash screen, `add` and `edit` help, `smart-lists` help, README, guides, workspace guides, and skills cover the 2.7.0 features: `--set-url`, `--clear-urls`, `--no-section`, smart-list sections and `show --smart-list`, and the messaging contact.

## 2.7.0 — 2026-11-28

### New

- Replace or remove rich links. `edit --private --set-url URL` replaces every rich link on a reminder with one, for example after the note it pointed to was renamed, and `edit --private --clear-urls` removes them all. `--url` still adds a link beside the others. MCP `update_reminder` takes `set_url` and `clear_urls`. Images are untouched. Thanks to @rayshan ([#79](https://github.com/viticci/remctl/issues/79)).
- Take a reminder out of its section. `edit --private --no-section` moves it back to the unsectioned part of its list, the same change as Reminders' "Move to Section > None", and leaves the section and its other reminders alone. With `--smart-list` or `--smart-list-id`, it takes the reminder out of that custom smart list's section instead. RemCTL reads the change back and reports `verified: true`; a reminder that isn't in a section reports `unchanged`. MCP `update_reminder` takes `no_section`. Thanks to @nutcracker ([#81](https://github.com/viticci/remctl/issues/81)).
- Read a custom smart list's sections as a board. `info --json`, `subtasks --json`, and `export --format json` report `smartListSections` for each reminder: the custom smart lists whose sections it is in, with `smartListId`, `smartList`, `sectionId`, and `section`, or an empty array. MCP `get_reminder` includes it. `show --smart-list NAME` (or `--smart-list-id ID`) lists the reminders that match a custom smart list, grouped by its sections, with the rest under Other. Thanks to @pflajszer ([#82](https://github.com/viticci/remctl/issues/82)).
- Set up a board without opening Reminders. `section-create NAME --smart-list BOARD --private` adds a section to a custom smart list, after its others, and `edit --private --smart-list BOARD --new-section NAME` creates one and puts the reminder in it. The Codex workspace's Section Create tool takes `smart_list` and `smart_list_id` ([#82](https://github.com/viticci/remctl/issues/82)).
- Set "When Messaging a Person". `add` and `edit` with `--private --messaging-contact PHONE_OR_EMAIL` (repeatable, or comma-separated) make Reminders show the reminder the next time you message that person in Messages, and `edit --private --clear-messaging-contact` removes it. `info --json` and `export --format json` report `messagingContact` as `{"phones": [...], "emails": [...]}`, or `null`. MCP `create_reminder` and `update_reminder` take `messaging_contact`, and `update_reminder` takes `clear_messaging_contact`. RemCTL takes the person's phone numbers or email addresses, which is what Reminders stores; it doesn't look up names, because that would need a Contacts permission RemCTL doesn't ask for. Thanks to @pflajszer ([#83](https://github.com/viticci/remctl/issues/83)).

### Fixes

- A broken install can be repaired. When some of RemCTL's files in `~/bin` had changed, the installer told you to move them out, then refused again because its record of the old install still listed the files you had moved. Files that are gone no longer block it, and in Terminal it now offers to move the changed files to the Trash and carry on. The uninstaller accepts the same state and names the files that changed. Thanks to @adamayers ([#84](https://github.com/viticci/remctl/issues/84)).
- The uninstaller works when the protected Python under `/Library/RemCTL/Python` is missing, for example after moving to a new Mac. It uses the copy inside the signed app instead of stopping with "Repair the installation before uninstalling" ([#84](https://github.com/viticci/remctl/issues/84)).
- `./install.sh --from-source` over an install from the download explains that the download is signed with a certificate this Mac doesn't have, and says to install the download again or use `--migrate-signing`, instead of failing in `codesign` ([#84](https://github.com/viticci/remctl/issues/84)).
- The installation guide has a new section, [Repairing a broken install](docs/installation.md#repairing-a-broken-install). Reinstalling never touches your reminders, which live in Reminders and iCloud.

### Compatibility

- The private helper reports protocol 5. The new rich-link, section, smart-list section, and messaging-contact writes need it and refuse an older helper before writing anything. Reinstall the app to get it.

## 2.6.0 — 2026-11-25

### New

- The MCP server serves a `reminders` skill through the [Skills extension](https://modelcontextprotocol.io/extensions/skills/overview) (`io.modelcontextprotocol/skills`) to clients on MCP revision 2026-07-28. It teaches an AI app how to plan a day, capture quickly, triage overdue reminders, delete and restore safely, when `private: true` is needed, and what to check after an uncertain result. Claude and Claude Code show it as `remctl:reminders` once Anthropic's skills over MCP beta is on for the account. Clients on older revisions see no change.

### Fixes

- When `create_list` or `update_list` times out, its hint now says to read the list back with `lists` or `get_list`. It used to point at `search` and `get_reminder`, which never show lists, so an AI app could create the list twice.

## 2.5.0 — 2026-11-02

### New

- Rich links can open apps. `--private --url`, subtask `url`/`urls`, and MCP `url` accept app links such as `obsidian://open?vault=Notes&file=Plan`, which Reminders shows as a link and opens in that app. Web links still need a public `http` or `https` host. `file:`, `javascript:`, `data:`, and file-server schemes such as `smb:` stay refused. The Codex workspace shows app links and opens them through the host. Thanks to @rayshan ([#76](https://github.com/viticci/remctl/issues/76)).
- `lists --json` reports each list's `sharingStatus`.

### Fixes

- Moving a reminder into a shared list failed with ReminderKit error `-3002`. RemCTL now copies it into the shared list with its subtasks and deletes the original only after the copy's fields, rich links, and subtasks read back the same. A move EventKit rejects with `-3002`, such as one out of a shared list, takes the same route. If the copy doesn't match, `list_move_copy_unverified` keeps the original. A copying move can't be combined with other edits and returns `list_move_requires_separate_edit`. Thanks to @oliverames ([#77](https://github.com/viticci/remctl/pull/77)).
- The Codex workspace fills tall and portrait windows instead of stopping at 1,200 pixels and leaving empty space below the list. Thanks to @jrn4z6vmwj-a11y ([#78](https://github.com/viticci/remctl/issues/78)).

## 2.4.0 — 2026-10-23

### New

- Make an existing reminder a subtask, turn a subtask back into an ordinary reminder, or reorder subtasks. The reminder keeps its ID, notes, dates, and other details: `reminder-move ID --parent PARENT_ID --private`, optionally with `--before`, `--after`, `--first`, or `--last`, and `reminder-move ID --top-level --private`. Thanks to @danielstengler-ai ([#63](https://github.com/viticci/remctl/pull/63)).
- Put a reminder in a section of a custom Smart List: `edit ID --private --smart-list "Flagged Tasks" --section "Next Up"`, or `--smart-list-id` with `--section-id` when names repeat. `smart-lists` shows each custom Smart List's sections with their IDs, and RemCTL reads the change back before reporting success. MCP `create_reminder` and `update_reminder` take `smart_list` and `smart_list_id`. Thanks to @davidgliu ([#61](https://github.com/viticci/remctl/pull/61)) and @marcodegra5 ([#75](https://github.com/viticci/remctl/issues/75)).
- MCP `update_reminder` accepts `flagged` with `private: true`.

### Fixes

- On macOS 15, alarms, repeat rules, assignments, and sharees were missing from every read, and changing a due date could leave Reminders showing the old time. Reminders numbers its record types differently across macOS versions, and RemCTL had those numbers hard-coded. It now reads them from the database. Thanks to @NSExceptional ([#74](https://github.com/viticci/remctl/pull/74)).
- A Capability Host that crashed could leave its background broker running. Every new host then quit with "already running", and launchd restarted it forever. The broker now exits with its host, and a starting host stops a leftover broker it can positively identify, then takes over. The installer does the same before replacing the old host, so upgrading from an affected install works. Thanks to @tkaufmann ([#66](https://github.com/viticci/remctl/issues/66)).
- The guided Full Disk Access helper accepts a host built from source with RemCTL's local signing certificate. When it can't accept a host, it gives working manual steps instead of repeating the same command. Thanks to @marcodegra5 ([#67](https://github.com/viticci/remctl/issues/67)).
- `flag`, `unflag`, `add --flag`, and the MCP flag tools use ReminderKit when the private helper is available, so they no longer launch Reminders.app. AppleScript remains the fallback. Thanks to @mymatejackson ([#65](https://github.com/viticci/remctl/issues/65)).
- Subtasks keep their order. Several `--subtask` options create subtasks in the order given, after any existing ones. `reminder-move` on a subtask reorders it under its parent instead of pulling it out. `subtasks`, `info`, and the workspace list subtasks in Reminders' order. Moving a parent to another list keeps its subtasks in order. Thanks to @danielstengler-ai ([#63](https://github.com/viticci/remctl/pull/63)).
- `edit` checks the target section before it writes anything, so a missing section no longer leaves a half-applied edit. Section membership uses the newest entry when Reminders stores more than one.
- MCP tool results stay under 48 kB, which is what clients accept. Larger results are trimmed, and `truncated` plus `resultBudget` say what was cut and how to get the rest. Paging stays correct, and the widget shows a Partial results notice. Workspace pages are never trimmed. Thanks to @davidmaxschmidt ([#72](https://github.com/viticci/remctl/pull/72)).
- A write tool that times out reports `outcome: "unknown"`, so agents check before retrying instead of creating duplicates. `edit --url` no longer adds a URL to the notes when the same URL is already there. Thanks to @davidmaxschmidt ([#73](https://github.com/viticci/remctl/pull/73)).
- `doctor` gives the same verdict in Terminal and in MCP services that read through the Capability Host, and finds Claude Code and Codex installed in `~/.local/bin`. Thanks to @davidmaxschmidt ([#71](https://github.com/viticci/remctl/pull/71)).
- `sections` and `stats` skip sections left behind by deleted lists. Thanks to @davidmaxschmidt ([#70](https://github.com/viticci/remctl/pull/70)).
- The Codex and Claude Code plugins find RemCTL in `$REMCTL_BIN_DIR`, `~/bin`, `~/.local/bin`, or on PATH. Thanks to @davidmaxschmidt ([#69](https://github.com/viticci/remctl/pull/69)).
- Requests no longer fail with `host_signature_invalid` when many arrive at once. A passed signature check is reused for up to a minute while nothing in the app changes, and a slow check reports `host_signature_check_timeout`, which is safe to retry. Thanks to @davidmaxschmidt ([#68](https://github.com/viticci/remctl/pull/68)).
- The installer and clients start the Capability Host when launchd holds back its launch, instead of timing out and rolling back. Thanks to @evaneus ([#64](https://github.com/viticci/remctl/pull/64)).
- Source builds find the local signing certificate on Macs where `codesign` ignores an explicit keychain. Thanks to @tashmurra ([#62](https://github.com/viticci/remctl/pull/62)).
- The installer copies the app out of the downloaded disk image before the administrator step, which failed on macOS 27.2.
- `add --flag` flags the reminder even when RemCTL recovers it after a bridge error.

## 2.3.1 — 2026-10-04

### Fixes

- Making a timed reminder all-day now removes the alarms that matched its due time, instead of moving them to midnight ([#60](https://github.com/viticci/remctl/issues/60)). Custom alarms stay as they are, and an explicit `--alarm` still takes precedence. The shared fix applies to the CLI, MCP tools, and plugins. Thanks to @elmgate for the report.

## 2.3.0 — 2026-10-03

### New

- Arrange lists, folders, custom Smart Lists, and pinned tiles in the Codex workspace with Move Up and Move Down. The order is saved on this Mac and survives refreshes and reopening the workspace. Reset Order restores the default order. This changes the RemCTL workspace order; it does not change Reminders.app. Thanks to @john-catalano ([#59](https://github.com/viticci/remctl/issues/59)).

### Fixes

- Custom Smart Lists appear inside their Reminders folders alongside ordinary lists. Collapsing a folder hides both kinds, and each Smart List keeps its navigation and pin controls. Thanks to @john-catalano ([#58](https://github.com/viticci/remctl/issues/58)).
- Onboarding recognizes an active Codex plugin even when the Codex command is absent from PATH. A desktop-only Codex installation gets plugin setup guidance. Thanks to @john-catalano ([#57](https://github.com/viticci/remctl/issues/57)).
- Codex and Claude Code plugin builds now track every shared Python module and both workspace assets. A new installed-surface check compares the CLI, sealed host code, workspace, packaged plugins, and installed plugin caches with the source build.

## 2.2.1 — 2026-10-02

### Fixes

- List colors stored as archived strings no longer crash `lists --json` or MCP list reads. The decoder unwraps the text and keeps the default color for malformed data. Thanks to @jeremedia ([#53](https://github.com/viticci/remctl/pull/53)).
- Ordinary agent calls through the Codex plugin return data without opening workspace tabs. The sidebar and explicit workspace command still open Reminders, and standalone MCP clients keep their widgets. Thanks to @hachinekooo ([#52](https://github.com/viticci/remctl/pull/52)).
- Renamed iCloud accounts are recognized by stable account ID and provider inside the signed host. Names and comma-separated overrides are not needed; known non-iCloud accounts remain excluded. If account records are unavailable, the previous name-based fallback remains. Based on @rodchristiansen's report and proposal ([#33](https://github.com/viticci/remctl/pull/33)).
- Stock 1.7.1 installations are recognized for an upgrade in place. Each command alias generated a different shell completion file, but the installer expected three identical files. The check now accepts the original alias files and the identical copies earlier 2.x installers accepted; modified files still require review. Corrected the legacy test fixture to generate each alias as 1.7.1 did. Thanks to @Sub-lime-time ([#56](https://github.com/viticci/remctl/issues/56)).

## 2.2.0 — 2026-10-02

### Fixes

- Smart lists that filter on No Priority work in RemCTL ([#55](https://github.com/viticci/remctl/issues/55)). Reminders stores No Priority as `none`, which RemCTL didn't know, so the workspace refused the whole smart list with "This smart list uses filters RemCTL cannot decode," and `smart-lists` called the filter unsupported. RemCTL now reads it everywhere, `smart-list-create` and `smart-list-edit` take `--priority none`, and the workspace's smart list editor has a No Priority option. Thanks to @john-catalano for the report.
- A custom smart list with no saved color is blue in the workspace, as in Reminders, instead of green. `smart-lists --json` now reports that blue as its `color`.
- The workspace's Today, Overdue, and Scheduled views and Claude Code's Today panel use the date Reminders displays, matching the CLI and MCP tools when an alarm differs from the due date.
- An absolute alert exactly one local UTC offset away from a zoned due time no longer makes RemCTL misread the due time as floating. For example, a 17:00 due time with a 15:00 alert in Rome stays 17:00, and another reschedule preserves the custom alert.
- Claude Code's Today panel no longer offers Undo for a repeating reminder. Uncompleting it cannot restore the occurrence that just advanced.
- Installing with an existing protected Python runtime includes the plugin packages and marketplace, so Codex can still install or refresh RemCTL from the signed host.

### Performance

- Smart-list pages and previews load full reminder details only for the returned page. Counts and filtering share lightweight fields and read tags and location alarms only when the filters need them.
- Statistics count reminders in one database scan instead of five.

## 2.1.0 — 2026-10-02

### New

- RemCTL is a Claude Code plugin. Add this repository as a marketplace (`/plugin marketplace add viticci/remctl`), then install `remctl@remctl`. The plugin connects RemCTL's tools and adds Today, a mod that shows today's reminders above the prompt: how many are left, which are overdue, and each list in its Reminders color. `/reminders` opens a pane grouped by list, where ✓ completes a task and Undo brings it back. Today needs Claude Code 2.1.287 or later. See [Use it in Claude Code](README.md#use-it-in-claude-code).

### Fixes

- Reminders from a deleted list no longer show up. Deleting a list can leave one of its reminders behind, unmarked; Reminders hides it, but `today`, `overdue`, `upcoming`, `flagged`, `search`, and `info` listed it as an open task in a list that `lists` couldn't find. Every read now skips reminders whose list is deleted.
- Searching completed reminders is fast again ([#54](https://github.com/viticci/remctl/issues/54)). Reminders indexes its deleted flag, and SQLite used that index instead of the one for each reminder's own rows, so every reminder read every saved link: about a minute for 8,000 reminders. The same mistake slowed the repeat rules RemCTL reads for every reminder it lists, plus tags, attachments, links, alarms, and subtasks, so long lists, exports, and the Codex workspace were slow too. Thanks to @sacoward, who traced it and proposed the fix.
- `remctl mcp install` and onboarding no longer give Codex or Claude Code a second RemCTL connection when the RemCTL plugin already connects it. In Codex, a connection left by an earlier `remctl mcp install` also hid the plugin's Reminders entry in the sidebar. `remctl mcp install` now removes that connection, onboarding offers to, and `doctor` and `remctl mcp status` point it out. Claude Code connections added with `--scope local` or `--scope project` stay as they are.
- `remctl mcp status` and `doctor` read the profile that `CLAUDE_CONFIG_DIR` or `CODEX_HOME` points to, as `claude` and `codex` do, instead of reporting on the default one.
- `remctl doctor` no longer crashes with "File name too long" when it runs under a long command line, as AI agents' shells often do. It looks for an app path in the command line that started it, and checking a match thousands of characters long raised an error instead of finding nothing.

## 2.0.4 — 2026-10-01

### Fixes

- `remctl mcp install --client tailscale` no longer ends with `NameError: name 'remctl_mcp' is not defined`. The setup itself worked, but the summary crashed before it printed the commands for your other devices. The bug dates back to the first Tailscale release; onboarding and `--json` were not affected.

## 2.0.3 — 2026-10-01

### Fixes

- Setting up another device on your tailnet no longer puts the endpoint's token in your shell files ([#51](https://github.com/viticci/remctl/issues/51)). The Codex instructions said to export it from `~/.zshrc`, which is often synced or committed with other dotfiles, and Codex by default passes variables like it to every shell command it runs. The other commands had the token in them too, so it landed in shell history and app config files. Now `remctl mcp config --format tailscale` prints commands without the token. Each device saves it once in its login Keychain, and Claude Code (`headersHelper`), Codex (`http_headers_helper`), Claude Desktop, and Hermes (`secrets.command`) read it from there when they connect. `remctl mcp token` marks the token as sensitive, and `remctl mcp install --client tailscale --json` no longer includes it. If you followed the old instructions, run `remctl mcp token --rotate`, save the new token in the Keychain on each device as [mcp.md](docs/mcp.md#1-save-the-token-on-the-other-mac) describes, and delete the old `export` line.

## 2.0.2 — 2026-09-30

### Fixes

- The download opens with a double-click. The disk image's 'Install RemCTL.command' was an unsigned script, which Gatekeeper refuses to open from the internet ("Apple could not verify…"). It's now 'Install RemCTL', a signed and notarized app that opens Terminal and runs the same installer.
- Upgrading RemCTL 1.7.1 through the download works. The installer stopped at 1.7.1's files with "Refusing to replace foreign, modified, or unmanifested files" and wanted a flag the disk image couldn't pass. It now recognizes an exact 1.7.1 and asks before replacing it. Older files it can't verify are listed, with an offer to move them to the Trash. Without a terminal to answer in, it changes nothing and says what to run.

## 2.0.1 — 2026-09-30

### Fixes

- A custom `PREFIX` works with the download and with `--from-source`. The installer puts the host's socket under the prefix, but the CLI looked for it in `~/Library/Application Support/RemCTL`, so every command that needs the host failed and onboarding couldn't grant permissions. The CLI now reads the socket from the host's LaunchAgent, and looks for that LaunchAgent in `~/Library/LaunchAgents`, where the installer puts it. ([#50](https://github.com/viticci/remctl/issues/50))
- Timed reminders saved without a time zone, as GoodTask and older versions of Reminders save them, report their real due time. Reminders stores their wall-clock time as if it were UTC, and RemCTL read it as an exact moment, so `dueDate`, `info`, and alarm moves on `edit` were off by the UTC offset: a 5 PM reminder showed as 1 PM in New York. Today, Overdue, and Upcoming already placed these reminders correctly in 2.0. ([#49](https://github.com/viticci/remctl/issues/49))

## 2.0.0 — 2026-09-30

### Install without Xcode or Python

- The default install is a notarized download. `RemCTL-arm64.dmg` contains the signed app and 'Install RemCTL.command' for Apple silicon; from a checkout, `./install.sh` downloads the release. Intel Macs build from source; that route has not yet been tested on Intel. The installer checks the full signature, the MacStories Developer ID, and Gatekeeper before installing anything, and never falls back to an unsigned build.
- `./install.sh --from-source` builds everything for free with Apple's Command Line Tools. It downloads a pinned, checksum-verified Python and signs the app with a certificate it creates in `~/Library/Application Support/RemCTL Signing`, without an Apple account. Later builds reuse that certificate, so permissions carry over.
- RemCTL ships its own Python 3.13. The host installs it into a root-owned, content-addressed folder under `/Library/RemCTL/Python` and checks every file against a signed manifest. It asks for an administrator password only when that exact runtime is missing, and never changes a system or Homebrew Python.
- New installer options: `--prebuilt APP`, `--allow-local-build`, `--build-output`, and `--migrate-signing`. The installer refuses to change the app's signing identity without `--migrate-signing`. `--from-source` keeps the Apple Development certificate recorded by earlier 2.0 prereleases.
- The app carries its own uninstaller and the Codex plugin marketplace in `Contents/Resources`. The Capability Host has a new icon, and the workspace's list artwork is rendered locally during installation.
- `doctor` and the socket client accept a certificate-pinned local signature as a stable identity, alongside Apple team identities.
- Builds include license notices for Python and the workspace's dependencies.
- The README and installation guide now cover both install routes and give upgrade steps for every starting point, from 1.x to 2.0 prereleases. Dated audits and validation records moved to `docs/notes`.

### Codex plugin

- New: a RemCTL plugin for Codex on the Mac, with a full Reminders workspace. It has list, column, and calendar layouts; an inspector for every field; drag and drop; a command palette; quick add; pinned list tiles; inline notes, link previews, and images; editors for smart lists, templates, groups, and Groceries lists; Recently Deleted; `.remctl`, JSON, and CSV export; and a reviewed import. Selected reminders can be attached to a conversation. See [docs/desktop-plugin.md](docs/desktop-plugin.md).
- The workspace is drawn like a Mac app: a glass sidebar that works like Reminders (gradient tiles, round list icons, collapsible groups), a wash tinted by the current list's color, section cards, and Kanban lanes where subtasks stay inside their lane. It follows the Mac's light or dark appearance, even when the host never reports a theme change, and each list remembers its own layout. Pop-up menus and the date picker are the workspace's own, instead of the web view's native controls.
- The plugin's version matches RemCTL: 2.0.0.
- `REMCTL_PLUGIN=1` starts `remctl mcp` in plugin mode, with 46 app-only tools on top of the standard 21 and the workspace UI. A new internal `workspace` command reads bounded snapshots through the host.
- MCP Events: the server advertises `events` with ten reminder and list events, delivered as signed webhooks with filters, retries, and expiry. The workspace hides it until a client can subscribe.

### Recurrence, import, and Groceries

- `edit --recurrence clear` (or `none`, `never`) removes a repeat rule, which also lets `-d clear` remove the due date in the same edit.
- `import --dry-run` validates a file without creating anything.
- MCP: `create_reminder` and `update_reminder` take `grocery` with `private: true`; `update_list` takes `groceries`, `standard`, and `grocery_locale`; `recurrence` accepts an exported recurrence object as a JSON string.

### Recently Deleted

- `deleted` and the `recently_deleted` MCP tool show Apple's recoverable reminders with numeric IDs, pagination, and nested subtasks. `info --include-deleted` and `get_reminder` with `include_deleted: true` can inspect them.
- `restore` and `restore_reminder` recover a parent and its subtasks into an explicit list in the same account. Recovery requires private API opt-in and verifies the original IDs and hierarchy.
- Delete help explains the recovery window. Deleted reminders have no edit or delete controls in the MCP widget.

### Images, rich links, and recurrence imports

- `add` and `edit` accept `--image` without confusing it with global image display options.
- Private rich links accept hostname DNS results in the fake-IP range used by TUN proxies. Literal fake-IP targets and other private DNS results remain blocked.
- JSON import and subtask JSON accept exported recurrence objects, including weekday positions, date filters, occurrence counts, and end dates. Invalid rules fail validation before writing.

### Installation fixes

- Custom-prefix installs place the LaunchAgent in `~/Library/LaunchAgents` so it starts at login. Upgrades migrate the old prefix-based plist after checking ownership, and restore it if publication fails.
- Protected Python errors identify the failing path, owner, mode, and condition. Installation docs explain the group-write repair needed by some python.org installs.
- The host uses the spawn working-directory function declared by older macOS SDKs.
- `doctor` distinguishes an unloaded signed host from missing permissions and gives its startup command.

### Notes, list colors, and live tests

- `edit ID --url URL` preserves existing notes. An explicit `--notes` value replaces them before appending the URL. The AppleScript fallback also supports clearing notes with `--notes ""`.
- `list-create --color gray` and `--color teal` now set the requested color. Color names ignore surrounding whitespace and case. The EventKit helper rejects unknown colors before saving.
- The private live matrix now skips standalone helper writes unless `--standalone-helper` is supplied. Those writes bypass the signed host and previously failed in a normal installation where only the host has Reminders access. Hosted CLI checks still run.
- Simplified the documentation and corrected stale tool counts, edit behavior, MCP routing guidance, and location-alarm details.

### Search, batches, locations, and typed metadata

Closes the gaps found by comparing RemCTL with `remindctl`, the Reminders CLI behind Hermes Agent's bundled skill ([docs/notes/remindctl-comparison-2026-09-26.md](docs/notes/remindctl-comparison-2026-09-26.md)).

- `search` matches saved rich links as well as titles and notes, ignores case and accents (`cafe` finds `Café`), and keeps `%`, `_`, and `\` literal. `--list` and `--list-id` limit it to one list; duplicate list names stop with the candidate ids. It no longer drops matches past 100 without saying so: `--limit` and `--offset` page through every match with `total`, `hasMore`, and `nextOffset`, and plain `--json` warns on stderr when more matches exist. The `--via-eventkit` search also matches the reminder's URL.
- `done`, `undone`, and `delete` take up to 50 ids. Every id is looked up before the first write, repeated ids are written once, and `--json` reports each id with `succeeded`, `failed`, and `uncertain` lists. `delete` confirms the whole batch once and still needs `--force` with `--json`.
- `done` no longer risks completing a repeating reminder twice. When the bridge timed out or crashed, it retried through AppleScript, which could advance the series by two occurrences. It now retries only when the bridge reported that it saved nothing, and otherwise reports `completion_uncertain`. A batch stops after an uncertain or stalled write, starts no write after 60 seconds, and reports the ids it did not reach as skipped.
- `--location-address` on `add` and `edit` turns a street address into a location alarm. The signed host looks it up with Apple's geocoder before anything is written, and RemCTL uses the match only when it is the only one, is street-sized, names the street or place typed, and the address gives a town or postal code. Apple's geocoder returns a best guess even for a street it did not find, so anything else stops the command, as do a personal label such as `Home` and a timeout. `remctl location-lookup` shows the match without writing. `add` now accepts every location option `edit` had. Radius must be 1 to 100000 meters, and non-finite coordinates are refused.
- `remctl list-info` returns one list with its section ids and sharees, which section and assignment writes need. `list-create --json` reports the new list's numeric `id`.
- MCP: `search` gained `list`, `list_id`, `limit`, and `offset` and always returns a page; `set_completion` and `delete_reminder` take `reminder_ids`, get 300 seconds, and `set_completion` is no longer marked idempotent; `create_reminder` and `update_reminder` take `private: true` plus synced tags, rich links, sections, subtasks, assignment, Early Reminders, urgent state, and coordinate or address location alarms. Without the opt-in those fields are refused and the plain tag and URL fallbacks are unchanged. New tools: `get_list`, `resolve_location` (the only tool marked `openWorldHint`), `create_list`, and `update_list`. Batch results survive a nonzero exit, and the widget shows them per id.
- `remctl mcp config --format hermes` prints the `mcp_servers` entry for Hermes Agent. [docs/hermes.md](docs/hermes.md) explains the setup and how RemCTL differs from `remindctl`.

### Runtime review fixes

- Reject unauthenticated HTTP requests before reading their bodies. Reject negative, duplicate, and unsupported body framing; bound open connections and legacy sessions. Malformed headers, cancellation IDs, and Unicode no longer crash request handling.
- Keep request IDs and cancellation within each client session. Reject duplicate active IDs and honor cancellation while a stdio command is still queued, before it can write.
- Pass empty notes through MCP so `update_reminder` can clear them. Preserve created IDs and retry details when imports or private writes partly succeed.
- Write private config files atomically. Use private, unique temporary files for client registration and preserve each backup, avoiding predictable temporary-path overwrites.
- Read the current token for each HTTP request so rotation also revokes credentials on manually started endpoints. Report failed service restarts and unhealthy Tailscale setup as failures. Upgrades reload and verify an already-loaded HTTP endpoint so it uses the new runtime.

### MCP server

- Added `remctl mcp`, a local MCP (Model Context Protocol) server over stdio with no third-party dependencies. It implements the stateless MCP 2026-07-28 revision (`server/discover`, per-request `_meta` protocol and capability fields, `resultType`, `serverInfo` and cache hints on every result, `-32022` version errors with the supported list) and supports `initialize`-based clients on 2025-11-25, 2025-06-18, 2025-03-26, and 2024-11-05. Verified against the official MCP Python SDK 2.2 client in modern and legacy modes.
- Twenty-one tools with input schemas, output schemas, annotations, and structured results: `today`, `upcoming`, `overdue`, `flagged`, `search`, `show_list`, `lists`, `get_list`, `get_reminder`, `resolve_location`, `create_reminder`, `update_reminder`, `set_completion`, `set_flagged`, `recently_deleted`, `restore_reminder`, `delete_reminder`, `create_list`, `update_list`, `doctor`, and a `run` tool for other data commands. Two prompts: `daily_review` and `plan_week`. Every tool runs the installed CLI with `--json`, so the signed Capability Host keeps owning macOS permissions and clients need no grants. RemCTL's structured stderr errors are returned as tool errors the model can act on; `notifications/cancelled` terminates the tool's subprocess.
- MCP Apps widget (`ui://remctl/reminders-v1.html`, extension `io.modelcontextprotocol/ui`, spec 2026-01-26), adapted from MacRemote's shared widget: reminder rows with Reminders-style check-off, reschedule, rename, and two-step delete, section headers, single-reminder cards, change confirmations with warnings, list and doctor views, host theming, and capability-scoped linkage with legacy aliases.
- New onboarding step and commands for supported clients: `remctl onboard` now offers to connect detected AI apps; `remctl mcp install` uses `claude mcp add` for Claude Code, `codex mcp add` for Codex, and a backed-up merge into `claude_desktop_config.json` for Claude Desktop and Cowork; `remctl mcp bundle` builds a one-click `.mcpb` desktop extension; `remctl mcp status`, `config`, and `remove` complete the set. `doctor` gained an `mcp_clients` check. `mcp` joins the local command set (seven local commands; data commands run in the host).
- The installer publishes `remctl_mcp.py`, `remctl_mcp_widget.html`, and the MCP icons in the same ownership manifest; the uninstaller removes them.

### Other devices over Tailscale

- `remctl mcp serve --http` runs the same server as a Streamable HTTP endpoint on the loopback interface: bearer-token auth on every request, `Origin` and `Host` validation, the 2026-07-28 header mirroring rules (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name` with `-32020` on mismatch), `Mcp-Session-Id` sessions for legacy clients, `GET /health`, and a keep-alive-safe reject path.
- `remctl mcp install --client tailscale` creates a private token (`~/.config/remctl/mcp-http.json`, mode 0600), installs the `net.macstories.remctl.mcp-http` LaunchAgent, and mounts the endpoint at `https://<mac>.<tailnet>.ts.net/remctl` with `tailscale serve`, so Claude Code, Codex, and other clients on the user's other tailnet devices can connect. `remctl mcp config --format tailscale` prints the commands per client; `remctl mcp token --rotate` rotates the token; `remctl mcp remove --client tailscale` tears it down. `doctor` reports the endpoint (`mcp_tailscale`).
- Verified with the official MCP Python SDK client over HTTPS in modern and legacy modes, and with `claude mcp add --transport http` and `codex mcp add --url`.

### Guided onboarding

- `remctl onboard` is now a step-by-step flow: macOS permissions, a health check that reads today's reminders, connecting each detected AI app with one question, and an optional Tailscale step that appears only when Tailscale is installed. It shows what is already done, asks before every change, and ends with the next steps. `--no-mcp` and `--no-tailscale` skip steps; `--json` reports without asking.
- Onboarding no longer re-requests permissions that are already authorized. Re-requesting an authorized grant through the host could block for minutes on a healthy Mac.

### Fixes

- `create_reminder` now reports the new reminder's numeric `id`, the id every other tool accepts. `remctl add --json` reports the CloudKit identifier as `id` and the number as `numericId`, so a model that passed the created `id` back to `get_reminder` was told `reminder_id must be an integer`. The CloudKit identifier is still reported, as `cloudKitId`. When RemCTL cannot read the number back, the result carries a `numeric_id_unavailable` warning rather than an id that cannot be used. The CLI's own `add --json` output is unchanged.
- `create_reminder` and `update_reminder` accept Apple's numeric priorities (`0`, `1`-`4`, `5`, `6`-`9`) as well as the names, and `tags` accepts a list of strings as well as a comma-separated string. Out-of-range numbers and unknown names are still refused. Without `private: true`, creation adds `#hashtags` to the title; synced tags require the private option.
- `doctor` no longer reports a starting Capability Host as a broken install. The host answers `unknown` until its first permission refresh lands, and `targetNotRunning` while macOS cannot reach Reminders. `doctor` graded both as failures, so `eventkit`, `automation`, `capability_host`, and `effective_access` failed and the command exited 1 while reads and writes worked normally. `doctor` now waits up to three seconds for the host to finish verifying, reports a permission it still cannot read as a warning, and keeps `effective_access` accurate. A refused or restricted grant is still a failure. Because the `doctor` MCP tool runs the CLI, a restarted host no longer makes that tool return an error.
- Connected AI apps and the tailnet service keep working after `brew upgrade`. `remctl mcp install` registered the Python it resolved to, which for Homebrew is a versioned folder such as `/opt/homebrew/Cellar/python@3.14/3.14.7/`. `brew upgrade` deletes that folder, and every app then failed to start the server. RemCTL now registers the formula's stable `opt` path, such as `/opt/homebrew/opt/python@3.14/bin/python3.14`. Run `remctl mcp install` once, and `remctl mcp install --client tailscale` if you use the tailnet endpoint, to rewrite existing entries.
- `doctor` and `remctl mcp status` judge an MCP connection by whether its Python still works, not by whether it is the Python that runs the check. Before, every app registered from another Python was reported as pointing at a different RemCTL path, and the verdict changed with the shell that ran `doctor`. A stale connection now names its reason: a different RemCTL path, a Python that no longer exists, or a versioned Homebrew Python. `doctor` also warns when the tailnet service starts such a Python.
- `doctor` no longer reports the tailnet endpoint as not serving when it runs without a terminal, for example as the `doctor` MCP tool from Claude on iPhone. The `tailscale` binary inside Tailscale.app acts as the command-line tool only when `TERM` is set; otherwise it tries to open the app and prints an error. RemCTL now sets `TAILSCALE_BE_CLI=1` for its Tailscale commands.
- `remctl mcp install --client tailscale` works when the tailnet service is already running. It failed with `Bootstrap failed: 5: Input/output error` and left the endpoint stopped, because `launchctl bootout` returns before launchd has stopped the old service. RemCTL now waits for the old service to exit before it starts the new one.
- Reinstalling the tailnet service no longer takes it offline for 10 seconds. RemCTL restarted the service right after `launchctl bootstrap` had started it, and launchd held that second start for its 10-second throttle. RemCTL now restarts the service only when the old one is still loaded.
- `remctl mcp status` no longer calls a connected Claude Code or Codex "not installed". Both install their CLIs in `~/.local/bin`, which GUI apps, LaunchAgents, and remote runners such as MacRemote often lack on PATH. Status now reads each app's own MCP config first, as `remctl doctor` does.
- `edit -d clear` and `update_reminder` with `due: clear` refuse a repeating reminder before they change anything, with the code `repeating_reminder_requires_due_date`. Reminders cannot save a repeating reminder without a due date. Before, the command waited up to 23 seconds, the AppleScript fallback applied the other changes in the same edit, such as a new title, and then failed with a message that did not say why. The AppleScript fallback now sets the date first, and when every write path fails, the error includes the bridge's own message.
- `add` and `edit` refuse a relative alarm (`15m`, `1h`, `1d`) on a reminder without a due date, with the code `relative_alarm_requires_due_date`. A relative alarm counts back from the due date, so Reminders saved it but it never fired. An alarm at a fixed date and time still works without a due date.
- `set_completion` refuses `completion_date` when `completed` is false. Before, it reopened the reminder and ignored the date without saying so.
- The AppleScript fallback for `done`, `undone`, `delete`, and `edit` finds reminders in lists that are inside a list group. It addressed the reminder through its list, which Reminders' AppleScript cannot see inside a group (error -1728). It now addresses the reminder by its id, as `flag` already did.
- MCP tools pass values that start with `-` as values. A search for `-urgent`, a new title such as `-Renamed`, or notes that begin with `--` made the command line read the value as an option and fail. The tools now use `--option=value` and `--`.
- The `run` tool finds the command behind top-level options. `run` with `["--format", "json", "mcp"]` started a second MCP server, because the guard took `json` for the command. It now skips top-level options and their values, including abbreviations such as `--form`.
- The reminders widget shows weekday names and the occurrence count for repeating reminders. RemCTL reports weekdays as EventKit numbers, where 1 is Sunday, and the count as `count`. The widget expected names and `occurrenceCount`, so it showed `weekly 2, 4` and left out the count.
- An all-day reminder's `dueDate` is midnight of its day, such as `2026-09-30T00:00:00`, in every time zone. Reminders stores the day as midnight UTC, and RemCTL printed that moment in local time: `2026-09-30T02:00:00` in Rome and `2026-09-29T20:00:00` in New York, the day before. `displayDate` is left out when it names the same moment.
- `today`, `overdue`, `upcoming`, and `stats` place a reminder on the day Reminders.app shows it. Reminders lists and labels a reminder at its display date, which follows an alarm at a fixed date and time. RemCTL used the due date for timed reminders, so a reminder whose due date had moved to Thursday while its alarm stayed on Tuesday was overdue in the app but missing from `today`. Human output and the MCP widget now label such a reminder at the app's time, and `info` prints both times. JSON keeps `dueDate` as the due date, with `displayDate` beside it.
- `edit -d` moves the alarm with the due date when Reminders stored that alarm more than once. Each device that handles a notification writes its own acknowledged copy of the alarm, and the copies sync. RemCTL moved the alarm only when a reminder had exactly one, so rescheduling such a reminder changed its due date but left the alarm, and the date Reminders shows, at the old time. `edit -d clear` had the same limit.
- The command guide's recurrence examples now include a due date. Reminders refuses to save a repeating reminder without one, so the examples failed as written.

### Documentation

- Rewrote the README, installation guide, command guide, MCP guide, architecture guide, and the agent SKILL in plain language, covering both the CLI and the MCP tools.

### Cleanup

- Avoid repeated per-reminder tag and subtask-count queries when batch reads find no extras.
- Reduce repeated work in ASCII table-width measurement, limited EventKit read sorting, and Capability Host request handling.
- Close duplicated file handles if terminal or permission-channel setup fails. Slow Full Disk Access checks no longer hold the permission-status cache lock.
- Remove unused internal helpers and declarations.

## 1.8.0 — 2026-09-04

### Signed Capability Host

- Added a persistent, signed `RemCTL Capability Host.app` and per-user LaunchAgent. The host is the single macOS TCC identity for Full Disk Access, Reminders, and Automation, so Terminal, Hermes, Codex, and other callers no longer need separate grants.
- Normal `auto` mode routes all 49 permission-bearing commands through the owner-only Capability Host socket and protocol 2. Six setup and display commands remain local: `completion`, `doctor`, `list-symbols`, `onboard`, `permissions`, and `setup`. `REMCTL_CAPABILITY_HOST=force` requires the host; `REMCTL_CAPABILITY_HOST=direct` bypasses it for diagnostics and development.
- Hosted file inputs are opened by the caller and transferred as descriptor-backed capabilities. Interactive destructive confirmations, TTY behavior, stdout/stderr ordering, signals, and cancellation remain supported across the host boundary.
- **Correction to the 1.5.0 attachment-path guidance:** in hosted output, `attachments[].path` is host-verified metadata, not a caller-readable file capability. The 1.5.0 note below records the earlier direct-execution behavior; with the signed host, callers must use supported RemCTL delivery or rendering and must not receive Full Disk Access merely to open a protected path.
- The host runs the complete protected CLI from a sealed Python archive, verifies its signed parent and runtime before dispatch, and fixes the bridge, private helper, store, and scratch paths for each invocation. The public client remains compatible with Python 3.10+, while a live host install requires a protected Python 3.13+ runtime.
- `install.sh` now publishes the app, sealed runtime, secure socket, and LaunchAgent as one verified transaction, with rollback to the previous generation on failure. `uninstall.sh` uses guarded, identity-checked removal and refuses foreign or unexpected paths. Live installs preserve a stable signed identity so upgrades keep the same TCC grants.
- Installed bin files now have a hash-based ownership manifest. Upgrades and uninstall fail closed on modified, foreign, or unmanifested paths; `--adopt-existing-install` is a one-time, manually reviewed migration for exact official 1.7.1 files or an expected prerelease signed-host installation, not arbitrary older or custom files.
- `import` now accepts bounded piped JSON with `import -`, validates the complete document before writing, reports each confirmed JSON-mode success on stderr, returns one final JSON summary on stdout, and exits nonzero with `status: "partial"` when runtime failures leave a subset imported.

## 1.7.1 — 2026-08-13

- `show` now follows Reminders' persisted manual display order instead of always falling back to reminder creation order. The fix applies to JSON, plain, and table output, including each child list shown through a list group. Rows that have not merged into the ordering record yet remain visible after the positioned rows in their previous stable order.
- Expanded custom smart-list pin validation. The disposable private matrix now covers name and numeric-ID targeting, repeated idempotent pinning, current and protocol-1 payloads, positive/cleared `pinnedDate` readback, filter and identity preservation, built-in isolation, and cleanup.

## 1.7.0 — 2026-08-13

Added reminder ordering, required confirmation flags for scripted deletion, and fixed private API compatibility on Tahoe and Golden Gate.

### Reminder ordering

- Added `reminder-move --private` with `--before`, `--after`, `--first`, and `--last`. It changes display order without moving the reminder to another base list.
- Ordinary-list ordering and unsectioned, manually ordered custom smart lists are supported. Sectioned custom smart lists are refused before saving because their secondary-level ordering contract has not been verified.
- Every successful move re-reads the local Reminders store and returns `verified: true`. The helper protocol is now 2, so an older helper fails the existing preflight instead of receiving an unknown ordering payload.
- The design was informed by PR #26 from @davidgliu and implemented independently after cross-version ABI inspection and disposable write/readback testing.

### Deletion confirmation

- `delete`, `list-delete`, `section-delete`, `group-delete`, `smart-list-delete`, and `template-delete` now require `--force` whenever `--json` is present or stdin is not interactive.
- Without `--force`, JSON workflows receive a structured `confirmation_required` error on stderr, stdout stays empty, and no write occurs. Human confirmation prompts are written to stderr and retain their existing behavior.
- Fixes #27, reported by @tux234.

### Private ReminderKit compatibility

- Grocery fallback categorization preserves Tahoe's grocery-context/UUID contract and adds Golden Gate's list-change/`REMObjectID` contract. The unsafe Tahoe `REMObjectID` alternative is explicitly rejected by the implementation and audit.
- Built-in smart-list pinning no longer sends built-in IDs through the custom-list fetch. It keeps the generic path on hosts that expose it and fails before saving on hosts that do not. Custom smart-list pinning is unchanged.
- `remctl-private` now exposes a read-only `capabilities` action with watched selector availability, normalized encodings, the host OS, and `saveCalled: false`. The ordering selector set is included in protocol-2 capability reports.
- Corrected the `REMColor.colorSpace` declaration to `NSUInteger`, removed dead helper code, and documented the Tahoe/Golden Gate audit and validation boundaries.

## 1.6.1 — 2026-07-30

Fixed flag writes and added recurrence intervals and rules for specific weekdays of a month.

### Recurrence: intervals and Nth-weekday rules

- **`xN` interval token** right after the frequency, for every frequency: `daily x2`, `weekly x2 thu`, `monthly x3 15`, `yearly x2`. N is 1–999. The CLI now accepts intervals already supported by the bridge.
- **Monthly Nth-weekday rules**: `monthly 4th-fri` is the 4th Friday of each month, `monthly 1st-mon,3rd-mon` the 1st and 3rd Monday, `monthly last-fri` (alias of `-1-fri`) the last Friday, with negative forms down to `-5-fri`. Ordinal suffixes are validated (`4st-fri` is rejected), Nth-weekday tokens cannot be mixed with plain day-of-month numbers, and the forms are monthly-only. Prefer `last-fri` over `5th-fri`: EventKit silently skips months without a fifth Friday.
- **Round-trip.** Parsed rules carry a `weekNumbers` array parallel to `daysOfWeek`; `remctl-bridge` validates it before constructing `EKRecurrenceDayOfWeek` (out-of-range or wrong-frequency week numbers raise an uncatchable NSException inside EventKit, so they are rejected at the boundary) and emits it back on EventKit reads. Database reads report the pinning as `daysOfWeekDetailed` entries with `weekNumber`, as before. Human output renders `monthly 4th Fri`, `monthly last Fri`, `every 2 months 4th Tue`.
- **Occurrence-count rendering changed**: a rule ending after N occurrences now renders as `daily, 5 times` instead of `daily x5`, because `x5` now reads as the interval input token.
- **Hardened numeric parsing.** Recurrence digit tokens now use `isdecimal()` with bounded lengths; the old `isdigit()` path let `monthly ²` and multi-thousand-digit tokens raise tracebacks instead of a parse error.
- Design informed by PR #23 from @edequalsawesome; implemented fresh with validated ordinal suffixes and the `last-fri` alias.

### Flagging fixes

- **Fixed: flagging reminders in group-nested lists silently did nothing.** Reminders' AppleScript dictionary does not expose lists inside groups, so the old list-scoped script (`tell list "<name>"`) always failed for them with `-1728`; the command then fell back to remctl-bridge, which set priority as a "flag proxy" and reported success without ever touching the real flag. `flag`/`unflag` and `add --flag` now address the reminder at application level (`reminder id …`), which resolves reminders in every list, nested or not. (Reported by Brett Rosenberg.)
- **AppleScript errors are reported.** When the flag write fails, `flag`/`unflag` exit 1 with the underlying osascript error — under `--json`: `{"status": "error", "code": "applescript_flag_failed", …}` on stderr — instead of a success result. `add --flag` failures now include the error text in the stderr warning and a `warnings` array in the JSON payload.
- **Priority is never touched by flagging.** The bridge's priority=1 proxy is gone: `flag`/`unflag` no longer fall back to the bridge, and remctl-bridge now refuses `flag`/`unflag` actions and `flagged` payload fields outright instead of mutating priority (the old `unflag` proxy could wipe a High priority to none). Requires rebuilding the bridge via `./install.sh`.
- Regression coverage: app-level addressing, stderr surfacing, error-not-fallback on AppleScript failure for both commands, and the `add --flag` JSON warning.

## 1.6.0 — 2026-07-30

Write confirmations are now fully machine-readable: every `edit` outcome under `--json` identifies the reminder it touched, and the no-op path no longer breaks parsers.

- **`edit … --json` echoes `title`** on all four write paths (bridge, private-only, AppleScript fallback, and clone-delete moves between lists), matching the existing `add`/`done`/`undone`/`delete` convention. Agents and UI consumers can confirm a write without a follow-up `info` call.
- **Structured no-op result.** `edit` with nothing to change used to print the bare line `Nothing to update.` even under `--json`, breaking any strict parser. It now emits `{"status": "unchanged", "code": "nothing_to_update", "id": …, "title": …, "message": "Nothing to update."}` on stdout with exit 0. `status` is deliberately not `error`, so consumers that branch on error states keep working. Human (non-`--json`) output is byte-identical to before.
- Regression coverage for the title echo on every write path and for the structured no-op (including that it never falls through to AppleScript).

## 1.5.1 — 2026-07-18

- Fixed a startup crash on Python 3.14 caused by the literal percentage in the `--image-width` help text being interpreted as an argparse formatting token. Root help, diagnostics, and normal commands now construct the parser correctly across supported Python versions.
- Added regression coverage for formatting the root help text with the literal `~40%` default intact.

## 1.5.0 — 2026-07-18

Image attachments now include verified local paths in JSON and can appear as terminal previews.

### For agents

- **Attachments in JSON, everywhere.** `info --json` and every list command's JSON (`show`, `today`, `upcoming`, `overdue`, `flagged`, `urgent`, `search`) now include an `attachments` array on any reminder that has attachments; the key is omitted when there are none. Subtask attachments remain `info`-only.
- **Verified file paths.** Each entry is `{filename, type, path, resolved, uti, width, height}`. `path` points at the actual file inside Reminders' group container (`Files/Account-*/Attachments/`), verified by hashing the file and matching it against the attachment's stored SHA-512 before it is reported. At the time of 1.5.0, vision-capable agents using direct execution could open the file directly. **Current hosted-flow note:** a signed-host caller receives verified path metadata but may not be able to open the protected file; see the 1.8.0 correction above. Legacy attachments that were never downloaded to this Mac report `path: null` and `resolved: false` — treat as unavailable, not as an error.
- **Batch-loaded.** List commands resolve attachments with constant-query batch preloads (no N+1), and path verification is memoized per process, so `show --json` on large lists stays fast.

### For people

- **Inline image previews.** `remctl info <id> --images` renders image attachments right in the terminal; list commands render with `--images --verbose`. Protocol auto-detection: Kitty graphics on Ghostty/Kitty/WezTerm/Konsole (PNG and JPEG passed through unmodified, other formats converted via `sips`), iTerm2 inline images (also Blink on iOS over SSH), and a truecolor half-block renderer elsewhere. Terminals without a usable protocol skip rendering — the plain filename lines always print.
- **Terminal-aware sizing.** Render width defaults to ~40% of the terminal's columns (capped 24–100 cells, half-block 64). Override with `--image-width N` or `REMCTL_IMAGE_WIDTH`.
- **Trailing badges in list output.** Human one-line summaries can now end with 🔗 (reminder has a rich link) and/or 🌄 (reminder has an image attachment), batch-loaded so they add no per-reminder queries. Badges appear in `show`, `search`, `today`, `upcoming`, `overdue`, `flagged`, `urgent`, group show, and subtask lines — never in JSON, CSV, table mode, or EventKit fallbacks.
- **Zero new dependencies.** Everything works on a stock macOS: rendering is stdlib-only, using Pillow if it happens to be installed and macOS `sips` with a built-in BMP decoder otherwise. First-time installs need nothing new.

### Rendering limits

- Renders only on a real TTY — never in pipes, `--json`, or table mode, so automation never sees escape sequences (`REMCTL_IMAGES_FORCE=1` exists as a test-only override).
- Files larger than 16 MB stay in JSON but skip rendering (`(preview unavailable)`).
- Legacy attachments that never synced to this Mac show `(file not downloaded on this Mac)` instead of failing.
- Global flags work before *and* after the subcommand (`remctl --images info 847` and `remctl info 847 --images` are equivalent); unknown `REMCTL_IMAGE_MODE`/`REMCTL_IMAGE_WIDTH` env values produce a one-line stderr warning instead of silent fallback.

### Notes

- Kitty escape sequences send `q=2` on the first chunk so terminals don't write graphics responses into your shell.
- ASCII-art rendering was removed during testing — modes are `kitty`, `iterm2`, `halfblock`, `none` only.
- Tests: 278 → 349, covering JSON shapes, path resolution and tamper rejection, schema drift, every render mode, the sips/BMP fallback, CLI guards, badges, batch-query counts, and flag parsing order.
