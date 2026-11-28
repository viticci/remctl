# Architecture

RemCTL separates the part that talks to you (the client) from the part that holds macOS permissions (the Capability Host). The client sends data commands to the host; setup commands run locally.

## Components

```text
AI app (Claude Code, Claude Desktop, Cowork, Codex, other MCP clients)
  └─ remctl mcp                      MCP server: stdio, or HTTP behind Tailscale
       └─ remctl <command> --json    one subprocess per tool call

Codex plugin (REMCTL_PLUGIN=1)
  └─ remctl mcp                      same server, plus workspace tools and UI
       └─ remctl workspace …         bounded snapshots for the workspace

Terminal, scripts, agents
  └─ remctl                         the client (protected Python 3.13; a checkout runs on 3.10+)
       ├─ local commands           completion, doctor, list-symbols, mcp, onboard, permissions, setup
       └─ data commands         sent over an owner-only Unix socket (protocol 2)

RemCTL Capability Host.app            signed, persistent, started by a LaunchAgent
  ├─ holds Full Disk Access, Reminders, Automation, and optional Contacts
  └─ runs the same CLI from a sealed archive on a protected Python 3.13+
       ├─ reads the Reminders SQLite database
       ├─ remctl-bridge (Swift)       EventKit writes, address lookup
       ├─ remctl-private (ObjC)       ReminderKit writes, --private only
       └─ AppleScript                 flag fallback

remctl-permissions (Swift)            the Full Disk Access helper window
```

Default paths:

```text
~/bin/remctl                                          the client and its modules
~/Applications/RemCTL Capability Host.app             the host
~/Library/LaunchAgents/net.macstories.remctl.capability-host.plist
~/Library/Application Support/RemCTL/capability-host.sock
~/.config/remctl/                                     onboarding state, MCP endpoint config
~/.config/remctl/desktop/                             Codex plugin settings
~/.config/remctl/events/events.sqlite3                MCP Events subscriptions
/Library/RemCTL/Python/<content-id>/                  protected Python, shared by installs
~/Library/Application Support/RemCTL Signing/         certificate for your own builds
```

## Command routing

The client parses the command line first. Seven commands run in the client because they only touch local files or the terminal. Every other command carries data and runs in the host. `remctl_capability_policy.py` checks at startup that every parser command is in exactly one of the two sets.

`REMCTL_CAPABILITY_HOST` chooses the route:

- `auto` (default): use the host when it is installed and answers; otherwise run in the client.
- `force`: require the host; fail if it is unavailable.
- `direct`: run in the client. The client then needs its own permissions. `REMCTL_STORE_DIR` implies `direct`.

A hosted call sends the argument list, file descriptors for input files, and terminal state to the host over the socket. The socket directory is mode 0700 and the socket is mode 0600, owned by the user. There is no network listener and no token; the operating system checks the peer's user id. Confirmation prompts, signals, and cancellation cross the boundary, so `remctl delete` on a terminal still asks first.

The host verifies its own signature and runtime before running anything. A passed `codesign --verify --deep --strict` is reused for at most one minute per app path and running CDHash, and only while every file and folder in the bundle keeps the inode, size, mode, and modification and change times it had when that check passed. Writes, renames, links, and extended attribute changes all update those times, so any change inside the bundle verifies again before the next request. The result lives only in the host's memory, one check runs at a time, and a check that takes too long fails with the retryable `host_signature_check_timeout` instead of `host_signature_invalid`. It executes the CLI from an archive sealed into the app binary, with the bridge, the private helper, the store path, and scratch paths fixed by the installed generation. Caller-side helper overrides are ignored on the hosted route.

## The Capability Host

The host is an AppKit app signed with a persistent certificate: Developer ID for public downloads, or a locally generated certificate for free source builds. Existing Apple Development builds remain supported. macOS ties privacy grants to that identity. Updates preserve its designated requirement (the rule macOS uses to recognize the app) and reject identity changes unless the user explicitly passes `--migrate-signing`. A local certificate is pinned by its exact fingerprint; ad-hoc signing is rejected.

Portable builds carry their exact Python version and a signed manifest of its files. The host's administrator-only installer copies those bytes into a content-addressed, root-owned directory under `/Library/RemCTL/Python`. It verifies file hashes, modes, symlink containment and ownership before publication. The CLI and sealed host archive use that matching interpreter. The packaged app stays immutable when copied to a different user's home directory; the host accepts a user-specific socket, which the broker checks for safe ownership and permissions.

The LaunchAgent keeps the host running and restarts it after login. launchd can hold a RunAtLoad or KeepAlive start indefinitely, so the installer, clients, and `doctor` kickstart a loaded agent whose socket is missing. The native host runs the CLI's broker as its child. The broker exits as soon as the host does, even after a crash or SIGKILL that skips the host's signal handlers. If a broker from an earlier host still answers on the socket, a starting broker stops it only when it can prove it is an orphan: same user, adopted by launchd, running RemCTL's Python as the broker for this same socket, and still the same process (by start time) before each signal. Anything else on the socket still stops the new host as already running. `install.sh` publishes the app, the sealed archive, the LaunchAgent, and the socket as one transaction: it stages and verifies a complete generation, stops the old service, swaps the files, starts the new service, and only then commits. On failure it restores the previous generation. A hash manifest records every installed file so upgrades and the uninstaller refuse to touch files RemCTL does not own.

## Reads

Reads open the iCloud Reminders store read-only:

```text
~/Library/Group Containers/group.com.apple.reminders/Container_v1/Stores/Data-*.sqlite
```

Each account (iCloud, Exchange, CalDAV, on-device local) has its own `Data-*.sqlite` file in that directory. The core reads the single live store; the optional multi-account extension reads across them. See [Multi-account support](#multi-account-support).

Database reads include fields EventKit does not expose: sections, subtasks, tags, attachments, deep links, list colors and icons, recurrence details, urgent state, Early Reminders, and manual ordering. RemCTL never writes to the database.

List reads batch-load subtask counts, tags, and badge indicators in `remctl_serialization.py` and record explicit zeros so no per-reminder query follows.

Attachments: each attachment row stores a filename, a UTI, pixel dimensions, and a SHA-512 of the file. The file lives outside the database:

```text
~/Library/Group Containers/group.com.apple.reminders/Container_v1/Files/Account-*/Attachments/<sha512><ext>
```

`remctl_images.py` finds the file by trying candidate extensions and accepts it only when the hash matches. That verified path is `attachments[].path` in JSON. Rows without a hash are legacy attachments that were never downloaded; they serialize as `path: null`, `resolved: false`. Inline rendering (`--images`) is a display feature of the read side: Kitty graphics, iTerm2's protocol, or half-block characters, decided from the terminal, with Pillow when available and macOS `sips` otherwise.

### Limited reads through EventKit

`--via-eventkit` on `show`, `search`, `today`, and `upcoming` reads through `remctl-bridge` with public EventKit predicates. It does not change the route: on `auto` the host performs it. The result is a wrapper with `source`, `fidelity: "limited"`, `idWarning`, and `items` whose ids are EventKit identifiers. It has no sections, tags, private metadata, or table output. It exists for recovery when Full Disk Access is not yet granted.

## Writes

1. **EventKit through `remctl-bridge`.** The normal path for create, edit, list moves, complete, delete, recurrence, alarms, location alarms, notes URLs, and list management. The client validates input first; the bridge validates again and returns structured errors so the client can tell a permission denial from a move rejection.
2. **AppleScript.** Sets flags for `flag`, `unflag`, and ordinary `add --flag` when the private helper is unavailable or its flag write fails; EventKit has no flag property. Also a fallback for a few operations after a recovery check that prevents duplicates. A failed flag write returns an error.
3. **ReminderKit through `remctl-private`.** Used only with `--private`, plus two automatic cases. Flag writes from `flag`, `unflag`, and `add --flag` try ReminderKit first, because it works without launching Reminders.app and setting a flag is idempotent. Second, moves into a shared list, moves of a parent with subtasks, and pure list moves EventKit rejects (ReminderKit error `-3002` or another container rejection) copy the reminder into the destination with ReminderKit, check that the copy's fields, links, and subtasks match, and only then delete the original. The copy is not used for permission errors, timeouts, or moves combined with other edits.

`remctl-private` reads one bounded JSON request on stdin, performs one of a fixed set of actions, and saves through the Reminders stack. It never runs a shell, never accepts arbitrary selectors, and never writes the database. It answers a `protocol_version` handshake (currently 5). The client needs 2, 3 for `deleted` and `restore`, 4 for subtask moves (`reminder-move --parent`, `--top-level`, or a subtask's position) and custom smart-list sections, and 5 for replacing or removing rich links, leaving a section, creating smart-list sections, and the messaging contact. It refuses an older helper before writing. Paths that once failed silently now return explicit errors, and the account lookup accepts only CloudKit accounts.

**Address lookup.** `location-lookup` and `--location-address` ask `remctl-bridge` to geocode an address with CoreLocation's public geocoder. The bridge handles that action before it opens EventKit, so it needs no Reminders or Location Services permission, and it cancels the request after a deadline (10 seconds by default). It returns every match with its coordinates, address parts, and region size. The client then decides: it uses a match only when there is exactly one, its region is under about a kilometer, it names the street or place in the query, and the query also gives a town or postal code. Otherwise it stops before any write. The last two checks exist because Apple's geocoder returns one best guess even for a street it did not find. Address lookup contacts Apple; rich-link validation and Reminders synchronization may also use the network.

Private rich web URLs must resolve to public `http` or `https` hosts, or to `198.18.0.0/15` DNS placeholders used by TUN proxies. The placeholder exception applies only to hostnames, never literal IP URLs. Loopback, `.local`, private, link-local, multicast, reserved, and unresolved hosts are rejected before writing. App links such as `obsidian://` have no host to fetch and are accepted, except schemes that read local files, run script, or reach file servers (`file:`, `javascript:`, `data:`, `smb:`, and others listed in `BLOCKED_LINK_SCHEMES` in `remctl_runtime.py`). The client and `remctl-private` both check.

## The MCP server

`remctl_mcp.py` is a Model Context Protocol server with no dependencies beyond the standard library. `remctl mcp` runs it over stdio; `remctl mcp serve --http` runs it as a Streamable HTTP endpoint on the loopback interface.

Both transports use the same handler: `MCPServer.handle_message` takes one JSON-RPC message and returns the response. It implements the 2026-07-28 revision (per-request `_meta`, `server/discover`, `resultType`, cache hints) and the `initialize` handshake of 2025-11-25 through 2024-11-05. A request that carries the modern `_meta` fields is served statelessly; an `initialize` selects legacy semantics for that process (stdio) or that `Mcp-Session-Id` (HTTP).

Every tool builds an argument list for the CLI and spawns `<python> <remctl> <args> --json` with `REMCTL_SKIP_ONBOARD=1`. Standard output becomes `structuredContent` (arrays wrapped as `{"items", "count"}`); a nonzero exit becomes `isError: true` with RemCTL's structured stderr error when it emitted one. Calls run concurrently on a small thread pool; `notifications/cancelled` terminates the subprocess. Because the CLI is the only path, the host and its permissions are unchanged.

Cancellation is scoped to the stdio connection or the legacy HTTP session, including stdio calls waiting for a worker. Stateless HTTP requests have separate request-ID namespaces; a cancellation notification cannot cancel a different stateless request by guessing its ID. Partial writes retain their structured result, including created IDs, even when the command exits with an error.

The MCP Apps widget is one HTML file, `remctl_mcp_widget.html`, served as the resource `ui://remctl/reminders-v1.html`. The server attaches the widget to tools and results only for clients that negotiate the `io.modelcontextprotocol/ui` extension, and adds result hints under `_meta["net.macstories.remctl/ui"]` that tell the widget which view to render and which tools its buttons call.

The Skills extension (`io.modelcontextprotocol/skills`) serves one skill, `skill://reminders/SKILL.md`, to 2026-07-28 requests only. Its text is a constant in `remctl_mcp.py`, and `skills/list` and `skills/get` compute the digest and size from the same bytes `resources/read` returns.

With `REMCTL_PLUGIN=1`, `remctl_plugin.py` adds the Codex workspace: a single built page, `remctl_workspace.html`, served under a content-hashed `ui://remctl/workspace-<hash>.html` URI, plus app-only tools that read snapshots through the hosted `workspace` command (`remctl_workspace.py`). `remctl_events.py` implements MCP Events: while subscriptions exist, the MCP process polls the host for net changes and delivers signed webhooks. Events are advertised in every mode but hidden in the workspace until a client can subscribe; see [the Events notes](notes/events-2026-09-30.md).

The HTTP endpoint requires `Authorization: Bearer <token>`, validates `Origin` and `Host` against loopback and the Mac's Tailscale identity, mirrors the modern headers (`MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name`) against the body, creates `Mcp-Session-Id` values for legacy clients, and answers `GET /health` without a token. `remctl mcp install --client tailscale` stores the token in `~/.config/remctl/mcp-http.json`, installs the `net.macstories.remctl.mcp-http` LaunchAgent, and runs `tailscale serve` so Tailscale provides HTTPS and the network boundary. [mcp.md](mcp.md) documents the tools and the setup.

HTTP checks authentication before reading a body and closes rejected connections. It accepts one nonnegative `Content-Length`, up to 4 MiB, and does not accept transfer encoding. It allows 32 open connections and 256 legacy sessions; sessions expire after an hour without activity. An expired session gets HTTP 404 and must initialize again. Installation reloads an already-loaded HTTP service after publishing and checks its new process and health response.

Installed HTTP endpoints read the current token file for each request. Token rotation therefore revokes old credentials even when the endpoint was started manually. A missing or malformed token file denies access. Rotation does not undo a tool call that was already authenticated and started.

## Data model notes

**List appearance** lives on `ZREMCDBASELIST`: `ZCOLOR` (an archived `REMColor`), `ZBADGEEMBLEM` (an emoji as JSON or an emblem name such as `education3`), `ZISPINNEDBYCURRENTUSER` and `ZPINNEDDATE` for pins, `ZISGROUP` and `ZPARENTLIST` for groups, and the `ZSHOULDCATEGORIZEGROCERYITEMS`, `ZSHOULDAUTOCATEGORIZEITEMS`, and `ZGROCERYLOCALEID` columns for Groceries lists. Private writes use `REMSaveRequest.updateList`, `REMListChangeItem.setColor`, the appearance context's `setBadgeEmblem` and `setBadge`, `setIsPinned`, and the grocery context. `list-symbols` lists the 71 emblem names bundled in RemindersUICore; `--symbol` accepts only those because Reminders draws unknown names as the default icon.

**Groups** are list rows with `ZISGROUP`. `group-create` uses `REMSaveRequest.addGroupWithName`; membership changes set `REMListChangeItem.parentSubContainerID`; `group-delete` detaches children before removing the group. Reordering children detaches and reattaches them in reverse order because assigning a list to a group places it at the top.

**Groceries** sorting: after `add --private --grocery`, RemCTL polls section membership because Reminders sorts new items itself, and uses the private categorizer only for unsorted items. The categorizer differs by macOS release: Tahoe uses `categorizeGroceryItemsWithReminderIDs:` on the grocery context with UUIDs; Golden Gate uses `autoCategorizeRemindersWithReminderIDs:` on the list change with `REMObjectID` values. The helper picks the path by capability, never by name alone.

**Smart lists** are `REMCDSmartList` rows (`Z_ENT = 4`) with `ZSMARTLISTTYPE` and `ZFILTERDATA`, which on macOS 26 is UTF-8 JSON. `smart-list-create` resolves the CloudKit account, verifies `supportsCustomSmartLists`, calls `REMSaveRequest.addCustomSmartListWithName`, attaches the change item to the account, sets the supported-version fields to `20220430` (required, or Reminders shows zero filters), and sets the filter and appearance. The write path allows only filter shapes verified to appear in Reminders. Pinning a smart list updates `ZPINNEDDATE`; RemCTL reports a positive date as pinned. Built-in smart-list pinning depends on a generic fetch that Golden Gate no longer exposes, so it is capability-gated.

**Manual ordering** is stored as ordering JSON on ordinary lists and `REMCDManualSortHint_v1` rows. `reminder-move` inserts through `REMListChangeItem.insertReminderChangeItem:before/afterReminderChangeItem:` for lists and rewrites `REMManualOrdering` through `REMSmartListChangeItem.updateManualOrdering:` for unsectioned custom smart lists. Subtask moves (`reminder-move --parent`, `--top-level`, or a subtask anchor) use the parent's `REMReminderSubtaskContextChangeItem` or `REMReminderChangeItem.removeFromParentReminder`, keeping the reminder's identifier. `show` and `subtasks` apply the stored order to their rows; subtasks appear in the list's ordering record right after their parent.

**Templates** live in `ZREMCDTEMPLATE` (templates), `ZREMCDSAVEDREMINDER` (saved reminders, with a prefixed JSON `ZMETADATA`), and `ZREMCDBASESECTION` rows pointing at a template. Writes use `REMSaveRequest.addTemplateWithName:configuration:toAccountChangeItem:`, `addListUsingTemplate:`, and `updateTemplate` for deletion. Public template links are read but never created, because the private sharing call can report success without producing a link.

**Recurrence** is written through EventKit and read back from `ZREMCDOBJECT` rows. JSON reports `frequency`, `interval`, `daysOfWeek`, and `daysOfWeekDetailed` with `weekNumber` (0 any week, 4 the fourth, -1 the last). The bridge validates week numbers before constructing `EKRecurrenceDayOfWeek`, which otherwise raises an uncatchable exception.

**Entity numbers.** Core Data numbers entities alphabetically per model version, so a macOS update that adds an entity shifts every `Z_ENT` after it (`REMCDAlarm` is 15 on some systems and 16 on macOS 15.7). Alarm, assignment, recurrence-rule, and sharee queries look the number up by name in `Z_PRIMARYKEY` through `core_data_entity()` and fall back to the older constants.

**Due dates and alarms.** `dueDate` comes from `ZDUEDATE`; `displayDate` from `ZDISPLAYDATEDATE` when present. Reminders.app lists and labels a reminder at `ZDISPLAYDATEDATE`, which follows an absolute alarm set to another time than the due date, so `today`, `overdue`, `upcoming`, and `stats` bucket by it and fall back to `ZDUEDATE`. Date-only input creates all-day reminders through date components. On `edit -d`, absolute alarms equal to the old due time move with it; `edit -d clear` removes them. Reminders can store the same alarm more than once, one acknowledged copy for each device that handled the notification. Both rules act only when every alarm matches, however many copies there are. Alarms are `ZREMCDOBJECT` rows (`REMCDAlarm`) with triggers; relative, absolute, and location triggers serialize under `alarms`. Writing a location alarm replaces the previous one.

**Flags, urgent, Early Reminders.** Flags come from `ZFLAGGED`; flag writes use ReminderKit's flagged context when the helper is available, otherwise AppleScript addressed by reminder id so lists inside groups work; `remctl-bridge` refuses flag payloads. Urgent comes from `ZISURGENTSTATEENABLEDFORCURRENTUSER` and is written only with `--private`. Early Reminders live in `ZREMCDDUEDATEDELTAALERT` with a JSON mirror on the reminder (`dueDateDeltaUnit` 0 and `dueDateDeltaCount` -15 is "15 minutes before") and are written through `REMReminderChangeItem.dueDateDeltaAlertContext`, replacing existing alerts first.

**Shared-list assignment** resolves the sharee from local `REMCDSharee` rows and writes through ReminderKit's assignment context with the current user as originator.

## Output safety

Human output strips terminal control characters from titles, notes, URLs, list names, section names, and tags. JSON keeps the raw values.

## Permissions

The host is the only macOS privacy target: Full Disk Access for the database, Reminders for EventKit, Automation for AppleScript, and optional Contacts for looking up a messaging contact by name (`remctl permissions contacts`). Callers reach those grants through the socket and need none of their own. Direct mode is the exception: it runs in the caller, so a denied direct check is expected while the effective route is ready. `remctl onboard` requests the Reminders and Automation grants only when they are missing and guides the Full Disk Access step; `remctl doctor` reports the state.

## Private API compatibility contract

`remctl-private` has a read-only `capabilities` action for drift checks. It reports the host OS, the grocery categorization selectors, the generic and custom smart-list fetch selectors, normalized Objective-C encodings when available, and `saveCalled: false`. The grocery check creates an in-memory change object but never saves. Production dispatch is capability-based, as described above. The helper links `ReminderKit`, Foundation, and AppKit only. `scripts/live_private_matrix.py` runs a disposable write, read-back, and cleanup matrix against a live store; see [the private API audit](notes/private-api-audit-2026-08-12.md) and [the macOS 27 review](notes/macos27-compat-review.md).

## Multi-account support

Multi-account support is an optional module, `remctl_accounts.py`. `remctl` imports it inside `try/except ImportError`; when present, it binds to the core through four hooks and leaves default paths unchanged:

- `open_db()` delegates to `_db_opener` when the extension sets it, so core commands can read a different account's store.
- `build_parser()` calls `remctl_accounts.register_cli(p, sub)` to add `--account`, `--all-accounts`, `accounts`, and `config`.
- `main()` calls `remctl_accounts.install(cmds, a, sub)` to wrap command handlers with account scope.
- `remctl-bridge` accepts optional `calendarIdentifier` and `account` fields and adds `list_calendars` and `find_reminder`. `findListScoped()` delegates to the unchanged iCloud-only `findList()` whenever neither field is set.

`install.sh` and `scripts/build_capability_archive.py` ship the module alongside the other `remctl_*.py` sources, so it is part of the sealed host archive.

The extension classifies its commands with `remctl_runtime.register_extension_commands()` (`accounts` hosted, `config` local), and `remctl_mcp.py` imports its top-level options so the `run` guard parses `--account NAME` correctly. Custom stores (`REMCTL_DB`, config `dbPath`/`storeDir`) route direct like `REMCTL_STORE_DIR` and are never honored inside the host; `REMCTL_ACCOUNT_SCOPE` is forwarded to the host as explicit flags.

Accounts are discovered from each store's CoreData metadata and identified by the display name Reminders.app shows. Scope resolves from `--account`/`--all-accounts`, then `REMCTL_ACCOUNT_SCOPE`, then `accountScope` in `config.json`, then the single-account default. When it resolves to one account, output is byte-identical to the core.

`Z_PK` ids are local to each store. The extension opens one connection per account, never joins across stores, and stamps `account`/`accountType` onto already-serialized rows. Single-item commands scan the stores in scope, act on a unique match, and report an ambiguity error otherwise.

Exchange and other CalDAV reminders have no `ZCKIDENTIFIER`, so the extension resolves an EventKit `calendarItemIdentifier` through the bridge (`list_calendars`, then `find_reminder`), and creates reminders against a resolved `calendarIdentifier` so same-named lists in different accounts stay unambiguous. The config file also accepts `storeDir` and `dbPath`, the persistent equivalents of `REMCTL_STORE_DIR` and `REMCTL_DB`; environment variables win. Full details: [Multiple accounts](multi-account.md).

## Environment overrides

```bash
REMCTL_CAPABILITY_HOST=auto|force|direct
REMCTL_STORE_DIR=/path/to/reminders/store     # implies direct
REMCTL_BRIDGE_PATH=/path/to/remctl-bridge     # direct only
REMCTL_PRIVATE_PATH=/path/to/remctl-private   # direct only
REMCTL_PERMISSIONS_PATH=/path/to/remctl-permissions
REMCTL_CONFIG_DIR=/path/to/config
REMCTL_SKIP_ONBOARD=1
REMCTL_IMAGES=1
REMCTL_IMAGE_MODE=kitty|iterm2|halfblock|none
REMCTL_IMAGE_WIDTH=32
REMCTL_MCP_DEBUG=1
REMCTL_PLUGIN=1                                # Codex plugin mode for remctl mcp
NO_COLOR=1
```

Source-tree helper testing uses direct mode with explicit helper paths:

```bash
REMCTL_CAPABILITY_HOST=direct REMCTL_BRIDGE_PATH=./remctl-bridge remctl add "Test"
REMCTL_CAPABILITY_HOST=direct REMCTL_PRIVATE_PATH=./remctl-private remctl edit 123 --private --url https://example.com
```
