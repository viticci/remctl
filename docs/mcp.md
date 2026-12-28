# MCP Server

MCP (Model Context Protocol) is the open protocol AI apps use to discover and call tools. RemCTL ships a local MCP server, `remctl mcp serve`. With it connected, an AI app gets typed reminder tools instead of a command line to learn, and hosts that support MCP Apps show results as an interactive reminders widget.

The server uses only Python's standard library. Every tool runs the installed `remctl` command with `--json`. The signed Capability Host keeps owning the macOS permissions, so the AI app needs no grants of its own.

```text
AI app  ->  remctl mcp serve  ->  remctl <command> --json  ->  Capability Host  ->  Reminders
```

Two transports:

- **stdio.** The app launches `remctl mcp serve` as a child process. This is what Claude Code, Codex, Claude Desktop, Antigravity, and the [Codex plugin](desktop-plugin.md) use on this Mac.
- **Streamable HTTP over Tailscale.** A small HTTPS endpoint, reachable only from devices on your Tailscale network, for Claude Code, Codex, and other clients on your other devices.

## Connect an app on this Mac

`remctl onboard` offers this step. The same commands work any time:

```bash
remctl mcp install                          # every app found on this Mac
remctl mcp install claude-code
remctl mcp install codex
remctl mcp install claude-desktop
remctl mcp install antigravity
remctl mcp status
remctl mcp uninstall codex
```

| Client | What `remctl mcp install` does | Afterwards |
| --- | --- | --- |
| Claude Code | Runs `claude mcp add --scope user --transport stdio remctl -- <python> <remctl> mcp`. An older entry is replaced. With the [Claude Code plugin](../README.md#use-it-in-claude-code) enabled, it adds nothing and removes an older user-scope entry instead. | New sessions see the server. In an open session, type `/mcp` to reconnect. Tools appear as `mcp__remctl__<tool>`, or `mcp__plugin_remctl_remctl__<tool>` through the plugin. |
| Codex | Runs `codex mcp add remctl -- <python> <remctl> mcp`. With the [Codex plugin](desktop-plugin.md) enabled, it adds nothing and removes an older entry instead, because that entry hides the plugin's sidebar. | Codex clients that read the same configuration share that entry. Restart Codex after a removal. |
| Claude Desktop and Cowork | Adds `mcpServers.remctl` to `~/Library/Application Support/Claude/claude_desktop_config.json`. Every other key stays as it was, the file keeps its permissions, and a timestamped backup is saved next to it. | Quit and reopen Claude Desktop. The server appears in Claude chats and in Cowork on this Mac. |
| Antigravity | Adds `mcpServers.remctl` to `~/.gemini/config/mcp_config.json`, the same way. See [Antigravity](#antigravity). | Restart Antigravity, or start a new `agy` session. |
| Gemini app for Mac | Nothing automatic. If your account offers local servers, you add RemCTL [in the app](#gemini-app-for-mac). | Choose RemCTL with `@` in a new chat. |
| Hermes Agent | Nothing automatic. `remctl mcp config --format hermes` prints the `mcp_servers` entry for `~/.hermes/config.yaml`. | Paste it, then start a new Hermes session. See [hermes.md](hermes.md). |
| Other clients | `remctl mcp config` prints JSON, TOML, YAML, and shell snippets. | Paste into the client's MCP settings. |

To connect Claude Code to one project only, run `remctl mcp install claude-code --scope project` (writes the project's shared `.mcp.json`) or `--scope local` (just you) in the project's folder. Codex has no project command; paste the output of `remctl mcp config --format project-toml` into the project's `.codex/config.toml`. A project's files are shared, so both leave out your home folder and RemCTL's Python: `"command": "/bin/sh", "args": ["-c", "PATH=\"$HOME/.local/bin:$HOME/bin:$PATH\" exec remctl mcp serve"]`. That works for anyone who installed RemCTL in `~/.local/bin`, or in `~/bin`, where versions before 2.12.0 went; a folder of your own is added to the list. Those folders come before the rest of `PATH`, as in the RemCTL plugin, so an unrelated `remctl` command, such as Homebrew's Kerberos client, can't start instead. Doctor reads a `sh -c` command the way the shell runs it, and also accepts `${HOME}/bin/remctl` in a `.mcp.json`, which Claude Code expands itself (Codex doesn't). `remctl mcp status` and `doctor` count these connections: they read the `.mcp.json` of each project Claude Code lists in `~/.claude.json` and the `.codex/config.toml` of each project in Codex's `config.toml`, and show the project, as in `Claude Code (project: /path/to/project)`.

The user-wide and local launch command uses an absolute Python path so GUI apps with a minimal `PATH` can start the server. For a normal install, that's RemCTL's protected Python, `/Library/RemCTL/Python/<content-id>/bin/python3.13`. `remctl mcp config --format command` shows the exact command. (Maintainer installs that use a Homebrew Python get the formula's stable `opt` path, not the versioned `Cellar` folder that `brew upgrade` deletes.)

### Antigravity

The Antigravity app, its IDE, and its `agy` command read the same file, `~/.gemini/config/mcp_config.json`, so one entry covers them all. The app and the IDE load the tools the next time they start. `agy` loads them in a new session; in an open one, type `/mcp`. `agy mcp list` shows whether `remctl` is enabled.

Antigravity saves its own settings for a server in the same entry: `disabled`, `enabledTools`, `disabledTools`, `tools`, and `timeoutSeconds`. Running `remctl mcp install antigravity` again keeps those and replaces the rest. If you turned RemCTL off in Antigravity, it stays off, and `install`, `status`, `doctor`, and onboarding say so. To turn it on, use Antigravity's MCP settings or run `agy mcp enable remctl`. With `--json`, `remctl mcp status` marks that app with `"disabled": true`.

### Gemini app for Mac

`remctl mcp install` doesn't connect the Gemini app. The app does read Antigravity's `~/.gemini/config/mcp_config.json`, but its sandbox stops the `remctl` entry there from starting. Add RemCTL in the app instead, where you can turn on **Allow full file access**.

Gemini doesn't offer local servers in every account. If the form asks only for a **Server URL**, yours doesn't have them yet, and you can't connect RemCTL there.

1. In Gemini, open **Settings → Personal Intelligence** and click **Manage** next to **Connected Apps**, or open **Customize → Connectors** in the sidebar. Then click **+ Custom** and choose **Local MCP**.
2. For **Name**, type `RemCTL`, and add a short **Description**.
3. For **Command**, paste what this prints in Terminal:

   ```bash
   echo "$HOME/.local/bin/remctl mcp serve"
   ```

   If you installed RemCTL's commands somewhere else, use that folder instead of `$HOME/.local/bin`.
4. Turn on **Allow full file access**. Without it, Gemini's sandbox stops `remctl` from starting and the form says **Couldn't start server**. This lifts Gemini's own file limits for RemCTL's server. It isn't a macOS permission: the Capability Host still holds the access to Reminders, and Gemini reaches your reminders through RemCTL's tools.
5. Click **Next**, read what Gemini asks you to approve, and connect.

To use it, start a new chat, type `@`, and choose **RemCTL**. If you don't choose it, Gemini may answer that it can't reach your reminders without ever calling RemCTL.

If Antigravity is connected too, Gemini also finds that `remctl` entry and fails to start it. That doesn't affect the one you added. Leave the entry in place, because Antigravity uses it.

To disconnect, remove RemCTL on the same page. `remctl mcp uninstall` and `remctl mcp status` don't cover the connection you added in Gemini.

### One-click Claude Desktop extension

Claude Desktop's preferred way to add a local server is an extension bundle (`.mcpb`). Build one that launches the RemCTL installed on this Mac:

```bash
remctl mcp bundle --open
```

The bundle is written to `~/Downloads/RemCTL.mcpb`. Double-click it, or drag it onto Claude Desktop, and click Install. It points at your installed `remctl`, so reinstalling RemCTL keeps it working. Use the config route or the bundle route, not both.

## Connect your other devices (Tailscale)

Tailscale is a private network between your devices. If it is installed on the Mac, RemCTL can serve the MCP tools to Claude Code, Codex, Claude Desktop, and Hermes on any other device in that network. Nothing is exposed to the public internet.

`remctl onboard` offers this step when Tailscale is detected. To run it directly:

```bash
remctl mcp install tailscale
```

This does three things:

1. Creates a private token in `~/.config/remctl/mcp-http.json` (file mode 0600).
2. Installs a LaunchAgent, `net.macstories.remctl.mcp-http`, that runs `remctl mcp serve --http` on `127.0.0.1:7362` and restarts it after reboots. The endpoint is bound to the loopback interface only.
3. Runs `tailscale serve --bg --https=443 --set-path=/remctl http://127.0.0.1:7362`. Tailscale terminates HTTPS with a certificate for your Mac's tailnet name and forwards only tailnet traffic.

The endpoint is then `https://<your-mac>.<tailnet>.ts.net/remctl`.

If port 443 is already taken on your tailnet, or your access rules only allow certain ports, choose another one:

```bash
remctl mcp install tailscale --https-port 8443
```

The endpoint is then `https://<your-mac>.<tailnet>.ts.net:8443/remctl`. RemCTL remembers the port, so updates and repairs keep it. To move later, run the command again with another port, or with 443 to go back. The old address stops once the new one works, so change the address in your apps on the other devices. RemCTL won't use a port where Tailscale Funnel is on, because Funnel puts it on the public internet, and it won't replace another tool's `/remctl`. `--port` is different: it's the local port on the Mac, 7362 by default.

Print the setup commands for another device any time:

```bash
remctl mcp config --format tailscale
```

The commands don't contain the token. Each device keeps the token in its own login Keychain, and each app reads it from there when it connects. The token never goes into a command, a shell file such as `~/.zshrc`, or an app's config file. Those files are often synced or committed along with other dotfiles.

### 1. Save the token on the other Mac

On the Mac with RemCTL, print the token:

```bash
remctl mcp token
```

On the other Mac, save it in the login Keychain. `security` asks for the token, so it stays out of your shell history:

```bash
security add-generic-password -U -a remctl -s remctl-mcp-token -w
```

After a rotation, run the same command again to replace the token.

### 2. Connect each app

Every app runs the same one-line helper when it connects. The helper reads the token from the Keychain and prints the `Authorization` header as JSON. If the Keychain item is missing, it fails instead of sending an empty token:

```sh
t=$(/usr/bin/security find-generic-password -s remctl-mcp-token -w) && printf '{"Authorization":"Bearer %s"}' "$t"
```

**Claude Code** runs it as `headersHelper`. `\u0027` is the JSON escape for a single quote, so the whole object fits in one single-quoted shell argument:

```bash
claude mcp add-json --scope user remctl '{"type":"http","url":"https://<your-mac>.<tailnet>.ts.net/remctl","headersHelper":"t=$(/usr/bin/security find-generic-password -s remctl-mcp-token -w) && printf \u0027{\"Authorization\":\"Bearer %s\"}\u0027 \"$t\""}'
```

**Codex** runs it as `http_headers_helper`. `codex mcp add` has no option for it, so add this table to `~/.codex/config.toml`:

```toml
[mcp_servers.remctl]
url = "https://<your-mac>.<tailnet>.ts.net/remctl"
http_headers_helper = "t=$(/usr/bin/security find-generic-password -s remctl-mcp-token -w) && printf '{\"Authorization\":\"Bearer %s\"}' \"$t\""
```

The token never becomes an environment variable, so the shell commands Codex runs for the model can't read it.

**Claude Desktop** can't connect to a private URL directly. It starts the `mcp-remote` bridge (needs Node) through `/bin/sh`, which reads the token from the Keychain first and hands it to the bridge in its environment, not its arguments. `remctl mcp config --format tailscale` prints the entry to merge into `claude_desktop_config.json`.

**Hermes Agent** reads the token through its `secrets.command` helper. See [hermes.md](hermes.md#other-devices).

**Other clients** need the URL and an `Authorization: Bearer <token>` header. Give them the token through their own secret store or header helper, not a file you sync or commit.

**Linux and other systems** have no `security` command. Save the token with the system's credential store, for example `secret-tool store --label="RemCTL MCP token" service remctl-mcp-token` on Linux, and replace the Keychain read in the helper with `secret-tool lookup service remctl-mcp-token`. Without a credential store, keep the token in a file only you can read (`chmod 600`), outside any folder you sync or commit, and read it with `cat`.

Requirements: Tailscale running and signed in on the Mac, MagicDNS enabled, and HTTPS certificates enabled for the tailnet (Tailscale admin console, DNS page). Onboarding and `remctl mcp install` explain exactly which of these is missing.

Manage the endpoint:

```bash
remctl mcp status                     # URL, service state, serve mount, health
remctl mcp token                      # print the token (sensitive)
remctl mcp token --rotate             # new token; save it on each device again
remctl mcp uninstall tailscale  # stop serving; the token file stays for later
```

`remctl doctor` reports the endpoint under `mcp_clients` and warns (`mcp_tailscale`) when it is configured but not serving, when Tailscale Funnel makes its port public, or when its service starts a Python that's missing or that `brew upgrade` will remove.

Security notes:

- MCP requests need `Authorization: Bearer <token>`; requests without it get 401. `GET /health` is public.
- The token can read and change your reminders. If it was ever committed, synced, pasted into a chat, or shared, run `remctl mcp token --rotate` and save the new token on each device. Apps read it the next time they start or reconnect, so you don't need to add them again.
- On the Mac, the token lives in `~/.config/remctl/mcp-http.json` (mode 0600). If you keep `~/.config` in a dotfiles repository, exclude `remctl/`.
- The server checks the `Origin` and `Host` headers against loopback and your Tailscale identity, which blocks DNS-rebinding attacks from web pages.
- The endpoint has the same power as the CLI, including deletes. Only devices you own should hold the token.
- The endpoint is HTTP on loopback only. Tailscale provides HTTPS and the network boundary. Do not put the port on `0.0.0.0`.

## Tools

Every tool returns `structuredContent` plus the same JSON as a text block, so clients that ignore structured results still get the full output. Lists are wrapped as `{"items": [...], "count": N}`. Reminder rows carry the same numeric `id` the CLI uses.

| Tool | Arguments | Runs |
| --- | --- | --- |
| `today` | `include_overdue` (default true) | `today --json` |
| `upcoming` | `days` 1 to 365 (default 7) | `upcoming N --json` |
| `overdue` | none | `overdue --json` |
| `flagged` | none | `flagged --json` |
| `search` | `query`, `include_completed`, `list` or `list_id`, `limit` (1 to 500, default 100), `offset` | `search … --limit N --offset N --json -- QUERY` |
| `show_list` | `list` or `list_id`, `include_completed` | `show LIST --json` |
| `lists` | none | `lists --json` |
| `get_list` | `list` or `list_id` | `list-info LIST --json` |
| `get_reminder` | `reminder_id`, `include_deleted` (default false) | `info ID [--include-deleted] --json` |
| `resolve_location` | `query` | `location-lookup --json -- QUERY` |
| `create_reminder` | `title`, `list` or `list_id`, `notes`, `due`, `priority`, `recurrence`, `alarm`, `url`, `tags`, `flagged`, and with `private: true`: `grocery`, `section`, `section_id`, `new_section`, `smart_list` or `smart_list_id`, `subtasks`, `assign`, `early_reminder`, `urgent`, `messaging_contact`, `location_address` or `latitude` and `longitude`, `location_title`, `radius`, `proximity` | `add … --json -- TITLE` |
| `update_reminder` | `reminder_id` plus one or more of `title`, `list`, `list_id`, `notes`, `due`, `priority`, `recurrence`, `alarm`, `url`, and with `private: true`: `flagged`, `tags`, `set_tags`, `remove_tags`, `clear_tags`, `unassign`, `set_url`, `clear_urls`, `no_section`, `clear_messaging_contact`, and the `create_reminder` metadata fields | `edit ID … --json` |
| `set_completion` | `reminder_id` or `reminder_ids` (up to 50), `completed`, optional `completion_date` | `done` or `undone ID… --json` |
| `set_flagged` | `reminder_id`, `flagged` | `flag` or `unflag ID --json` |
| `recently_deleted` | `limit` (1 to 500, default 100), `offset` | `deleted --limit N --offset N --json` |
| `restore_reminder` | `reminder_id`, `list` or `list_id`, `private: true` | `restore ID --list LIST --private --json` |
| `delete_reminder` | `reminder_id` or `reminder_ids` (up to 50) | `delete ID… --force --json` |
| `create_list` | `name`, `color`, and with `private: true`: `symbol`, `emoji`, `groceries`, `grocery_locale`, `group` or `group_id` | `list-create … --json -- NAME` |
| `update_list` | `list` or `list_id`, plus `new_name`, and with `private: true`: `color`, `symbol`, `emoji`, `groceries` or `standard`, `grocery_locale` | `list-rename` or `list-edit --private` |
| `doctor` | none | `doctor --for-agent --json` |
| `run` | `args` (exact CLI arguments), optional `stdin` | that command |

Notes:

- `due` accepts `YYYY-MM-DD` (all day), `YYYY-MM-DD HH:MM` (timed), relative forms such as `tomorrow 09:30` or `+3d`, and `clear` in `update_reminder`. A repeating reminder must keep a due date, so `clear` on one is refused with `repeating_reminder_requires_due_date`, unless the same call also clears its `recurrence`.
- A relative `alarm` (`15m`, `1h`, `1d`) counts back from the due date. Without one, the call is refused with `relative_alarm_requires_due_date`; an ISO date works without a due date.
- `completion_date` applies only with `completed: true`.
- `recurrence` needs a due date. It accepts `daily`, `weekly`, `monthly`, `yearly`, an interval such as `daily x2`, weekdays such as `weekly mon,wed,fri`, month days such as `monthly 1,15`, and ordinal weekdays such as `monthly 4th-fri` or `monthly last-fri`. It also accepts a recurrence object exported by RemCTL, as a JSON string of up to 4,096 characters. In `update_reminder`, `clear`, `none`, or `never` removes the repeat rule.
- `run` refuses `mcp`, `onboard`, `setup`, `permissions`, `completion`, and `open` because they are interactive or setup commands, including when top-level options such as `--format json` come first. Include `--json`. Destructive commands need `--force`.
- Values that start with `-`, such as a search for `-urgent`, are passed as values, never as options.
- `delete_reminder` is annotated as destructive so hosts ask for confirmation. Supported accounts retain deleted reminders in Recently Deleted for up to 30 days.
- `recently_deleted` pages by parent and nests subtasks. Use `restoreId` with `restore_reminder`; a destination list in the same account and `private: true` are required. Recovery preserves IDs and verifies the whole hierarchy. An already active ID in that list returns `already_restored` without writing or verifying its former subtasks. For `restore_unconfirmed`, read `get_reminder` with `include_deleted: true` and refresh Recently Deleted before retrying. See [recovery details](commands.md#recently-deleted).
- Integer-like and boolean-like strings are accepted for typed arguments, because widget actions and some models send them as text.
- `create_reminder` reports the new reminder's numeric `id`, the same id `get_reminder`, `update_reminder`, `set_completion`, `set_flagged`, and `delete_reminder` take. The CloudKit identifier that `remctl add --json` calls `id` is reported as `cloudKitId`. When RemCTL cannot read the number back, the result carries a `numeric_id_unavailable` warning instead of an id that cannot be used.
- `priority` accepts the names `high`, `medium`, `low`, and `none`, and Apple's numbers (`0`, `1`-`4`, `5`, `6`-`9`).
- `tags` accepts a list of strings as well as a comma-separated string. Without `private`, `create_reminder` appends them to the title as `#hashtags`; with `private: true` they are synced Reminders tags.
- `private: true` is the typed form of the CLI's `--private`. It is required for synced tags, rich links, sections, subtasks, assignment, Early Reminders, urgent state, and location alarms, which use ReminderKit except for location alarms, which use EventKit. Without it, private-only arguments are refused before anything runs. `url` appends to notes; `create_reminder` can also add tags as title `#hashtags`. `update_reminder` requires `private: true` for tags. See [private-metadata.md](private-metadata.md).
- `update_reminder` with `list` or `list_id` moves the reminder. A move into a shared list, a move of a reminder with subtasks, or a move EventKit rejects copies the reminder and deletes the original once the copy matches; the result then has a new `id`, `oldId`, and `method: "clone-delete"`, so use the new `id` afterwards. Such a move can't be combined with other changes (`list_move_requires_separate_edit`); `list_move_copy_unverified` means the original was kept and both should be checked. Rich links in `url` and subtask URLs can be public web URLs or app links such as `obsidian://`.
- `subtasks` takes titles. An item can also be a JSON object string, such as `{"title":"Follow up","due":"2026-10-02"}`, with the fields the CLI's `--subtask` accepts. New subtasks follow existing ones in the order given; check `subtaskPlacement` in the private result. To make an existing reminder a subtask, or a subtask a reminder again, use `run` with `reminder-move`: `run({"args":["reminder-move","23882","--parent","23880","--private","--json"]})` or `run({"args":["reminder-move","23882","--top-level","--private","--json"]})`.
- `get_list` returns the list plus the section ids that `section_id` needs when two sections share a name, and the sharees that `assign` accepts. Prefer a sharee's address or id to a name.
- `lists` and `get_list` give every list, but not a group, a `deepLink` that opens the list in Reminders and an `infoLink` that opens its List Info sheet. `run` with `["list-link", "Work", "--json"]` returns only those two links, and `run` with `["link", "23880", "--json"]` returns a reminder's. See [Links](commands.md#links).
- `smart_list` or `smart_list_id` makes `section`, `section_id`, `new_section`, or `no_section` use that custom smart list's sections instead of the reminder's list. `run` with `smart-lists --json` returns those section ids, and `get_reminder` reports `smartListSections`.
- In `update_reminder`, `url` adds a rich link, `set_url` replaces every rich link with one, and `clear_urls` removes them. `no_section` takes the reminder out of its section. `messaging_contact` sets When Messaging a Person from phone numbers, email addresses, or a contact's name, and `clear_messaging_contact` removes it. A name needs Contacts access, which the user allows once with `remctl permissions contacts` in Terminal; `run` refuses `permissions`. All need `private: true`.
- `search` covers titles, notes, and saved rich links, ignoring case and accents. It always returns a page: `items`, `count`, `total`, `offset`, `limit`, `hasMore`, and `nextOffset`. While `hasMore` is true, call again with `offset` set to `nextOffset`. When two lists share a name, `list` fails and names their ids; use `list_id`.
- `set_completion` and `delete_reminder` take `reminder_ids` for a batch of up to 50, and always return the batch shape for them, even for one id. The result lists each id under `results`, plus `succeeded`, `failed` (not changed), and `uncertain`. It is an error unless every id succeeded, and the per-id results are kept either way. Do not retry an `uncertain` id without checking it with `get_reminder`: a repeating reminder advances one occurrence per completion, which is also why `set_completion` is not marked idempotent. Repeated ids are written once. A batch stops after a stalled or uncertain write and starts no write after 60 seconds; both tools allow 300 seconds.
- `location_address` is resolved to coordinates before anything is written. RemCTL uses the match only when it is the only one, street-sized, names the street or place typed, and the address gives a town or postal code. Anything else, or a personal label such as `Home`, stops the call with a structured error (`location_not_found`, `location_ambiguous`, `location_imprecise`, `location_unconfirmed`, `location_label_not_address`) and changes nothing. `resolve_location` runs the same lookup without writing; it is the one tool that contacts a service outside the Mac (Apple's geocoder), so it is marked `openWorldHint: true`.
- A successful result larger than 48 kB is cut to fit, because clients drop longer results silently. List links (`deepLink` and `infoLink` on lists) go first: if the result fits without them it is complete, so it isn't marked `truncated`, and `resultBudget.hint` says to get them from `get_list`. Otherwise, lists keep their first entries, starting with a page's rows and then the list with the most entries; when only single entries are left, the longest text, usually notes, is shortened and ends with `… [truncated]`. The result gains `truncated: true` and `resultBudget` (`totalBytes`, `hint`, and `cuts`, which gives each cut list's `path`, `totalItems`, and `returnedItems`, or each shortened string's `path`, `totalChars`, and `returnedChars`). A cut `search` or `recently_deleted` page also gets `count`, `hasMore`, and `nextOffset` for the rows it kept, so following `nextOffset` skips nothing. At least one row is always kept. A result that still cannot fit returns the error `result_too_large`. Errors and workspace pages are never cut.
- `set_flagged` and `create_reminder`'s `flagged` write the flag through ReminderKit, which does not open Reminders.app, when the private helper is available, and through AppleScript, which opens it, only otherwise or when the ReminderKit write fails. Neither needs `private: true`. `update_reminder` sets `flagged` (true or false) only with `private: true`, through ReminderKit with no fallback.
- `create_list` reports the new list's numeric `id`. `update_list` without `private` can only rename, through EventKit; with `private: true` it renames and changes appearance through ReminderKit.

Every tool descriptor has `title`, `description`, an `inputSchema` with `additionalProperties: false`, an `outputSchema` where the shape is fixed, and annotations (`readOnlyHint`, `destructiveHint`, `idempotentHint`, and `openWorldHint`, which is true only for `resolve_location`).

Errors use the two channels the specification defines. A malformed request or an unknown tool is a JSON-RPC error (`-32602`). A tool that ran but failed returns `isError: true` with `structuredContent.error`. When RemCTL emitted a structured error on stderr, for example `invalid_due_date` or `confirmation_required`, that object is passed through so the model can correct the call. A write tool that times out returns `timeout` with `outcome: "unknown"`, because the change may already be saved: read the reminder, or the list with `lists` or `get_list`, before trying again.

Two prompts are included: `daily_review` and `plan_week`.

## The skill

The server also serves a skill, a guide that teaches an AI app how to use these tools well, through the [Skills extension](https://modelcontextprotocol.io/extensions/skills/overview) (`io.modelcontextprotocol/skills`). The server instructions are one paragraph. The skill covers what they can't: planning a day, quick capture, triaging overdue reminders, deleting and restoring safely, when `private: true` is needed, and what to do after an uncertain result.

- There is one skill, `reminders`, made of one file: `skill://reminders/SKILL.md`, served as `text/markdown`.
- `skills/list` and `skills/get` return its frontmatter plus the file's SHA-256 digest and size. `resources/read` returns the file. All three results carry `ttlMs` and `cacheScope: "public"`. An unknown skill URI is `-32602`.
- Only 2026-07-28 clients see it. A legacy `initialize` session gets no Skills capability, and `skills/list` and `skills/get` answer `-32601`.
- The file is not in `resources/list`. Plugin mode serves the same skill.
- Claude Code lists it as `remctl:reminders` under `/skills`, in interactive sessions.

The skill's text lives in `remctl_mcp.py` (`REMINDERS_SKILL_BODY`), so a release ships it with no extra file. It is separate from the Codex plugin's skills and from the repository's `SKILL.md`, which also covers the command line and setup.

## The widget

RemCTL implements the [MCP Apps extension](https://modelcontextprotocol.io/extensions/apps/overview) (`io.modelcontextprotocol/ui`, spec 2026-01-26) with one self-contained page, `ui://remctl/reminders-v1.html`, served as `text/html;profile=mcp-app`. It loads no external resources and makes no network requests.

What it shows:

- **Reminder rows** (`today`, `upcoming`, `overdue`, `flagged`, `search`, `show_list`): check circles, title with flag, priority, and urgent marks, the list name when rows span lists, friendly due dates with overdue in red, a Repeats column when any row recurs, and section headers for `show_list`. Row actions: Mark Done, Reschedule and Edit Title with an inline field, and Delete with a two-step confirmation.
- **Reminder card** (`get_reminder`): notes, tags, link, subtasks, alarms, attachment count, and the same actions.
- **Change confirmation** (`create_reminder`, `update_reminder`, `set_completion`, `set_flagged`, `delete_reminder`, `create_list`, `update_list`): a headline per outcome, the new id, the resolved list, and warnings in amber, for example a created reminder whose flag step failed. A batch shows how many ids changed and lists each id that did not, with its reason.
- **Lists**, **doctor**, and a safe summary for `run`. `run` output shaped like reminder rows gets the rows view.

Widget actions are ordinary `tools/call` requests routed through the host, so the host's approval rules apply. A failed action shows a visible Failed state with the CLI's message; it never resets silently.

Linkage follows the extension's capability rule. A client that advertises `extensions["io.modelcontextprotocol/ui"].mimeTypes` with the Apps MIME type receives `_meta.ui.resourceUri` on tools and results, the resource in `resources/list`, and result hints under `_meta["net.macstories.remctl/ui"]`. MIME types are compared after normalization, so quoting, spacing, and extra parameters are accepted. Legacy clients that did not negotiate Apps receive only the flat `ui/resourceUri` and `openai/*` aliases. Modern clients without Apps receive nothing extra. `resources/read` always includes the sandbox policy.

## Codex plugin mode

The [Codex plugin](desktop-plugin.md) starts the same server with `REMCTL_PLUGIN=1`. In that mode, the server adds 49 tools to the standard 21, for 70 in total, and replaces the reminders widget with the workspace (`ui://remctl/workspace-<hash>.html`) and its settings. None of them is visible to the model, because a model call to a tool with a UI opens a Codex tab the agent can't close ([#93](https://github.com/viticci/remctl/issues/93)). The sidebar opens `open_workspace`, the model links to it (see [workspace links](desktop-plugin.md#workspace-links)), and the workspace calls the rest itself:

- Workspace: `open_workspace`, `open_selection`, `open_remctl_file`, `workspace_query`, `workspace_detail`, `search_mentions`, `read_settings`, `update_settings`, `read_sidebar_order`, `update_sidebar_order`, `workspace_mutate`, `workspace_catalog`, `export_remctl_file`, `review_import`, `import_remctl_file`, `workspace_attach_image`, `choose_reminder_details`, `event_activity`, `preview_smart_filter`, `export_attachment`.
- `manage_*` wrappers for groups, sections, sharees, tags, templates, smart lists, moves, pins, list deletion and renaming, stats, subtasks, and links to reminders and lists.

In plugin mode the server instructions are one short sentence that points to the plugin's reminders skill. Codex copies the instructions into every tool it shows the agent, and it hides tools from plugins in this format once they pass 8,000 bytes each or 64,000 bytes shared with other such plugins, such as NotesCTL. Codex also drops every parameter description from a tool whose parameters pass 5,000 bytes, as `update_reminder`'s do, so that tool's own description lists what needs `private`. A test keeps the 21 standard tools under 28,500 bytes; it counts higher than Codex does.

The plugin launches `remctl mcp serve` from `$REMCTL_BIN_DIR`, `~/.local/bin`, or `~/bin`, then from `PATH`. See [custom install locations](desktop-plugin.md#custom-install-locations) if RemCTL lives elsewhere.

## Protocol

The server follows the [2026-07-28 versioning rules](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning) with support for earlier revisions.

**Modern (2026-07-28).** Every request carries `_meta["io.modelcontextprotocol/protocolVersion"]` and `_meta["io.modelcontextprotocol/clientCapabilities"]`. `server/discover` returns the supported versions, capabilities, instructions, and server identity. Every result has `resultType: "complete"` and `_meta["io.modelcontextprotocol/serverInfo"]`. List and read results carry `ttlMs` and `cacheScope`. A request naming another version gets `UnsupportedProtocolVersionError` (`-32022`) with the supported list. A 2026-07-28 request missing one of the two required fields gets `-32602` with the same list. A modern `initialize` is refused with `-32601` and the supported versions.

**Legacy (2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05).** `initialize` echoes a requested version from that list, or answers `2025-11-25`. Results omit the modern fields, and the [skill](#the-skill) is not offered. A missing resource is `-32002`, as those revisions expect. JSON-RPC batches are accepted.

**stdio.** One JSON-RPC message per line. Requests are served concurrently by a small worker pool, so a slow tool call never blocks `ping`. `notifications/cancelled` terminates the tool's subprocess. The process exits when stdin closes.

**Streamable HTTP.** One POST per message on any path (`/remctl` behind Tailscale, `/` locally). Modern requests must send `MCP-Protocol-Version`, `Mcp-Method`, and, for `tools/call`, `resources/read`, and `prompts/get`, `Mcp-Name`; a missing or mismatched header is `400` with `-32020`. Unknown methods are `404` with `-32601`. Notifications get `202`. Legacy clients get an `Mcp-Session-Id` on `initialize`; an unknown session id is `404`, which tells the client to initialize again. `GET` is `405` because no server-initiated stream is offered. `DELETE` ends a session. `GET /health` needs no token and returns the version and supported protocol versions.

**Events.** The server supports the final [MCP Events extension](https://modelcontextprotocol.io/seps/3415-events-extension) (`io.modelcontextprotocol/events` under `capabilities.extensions`), with webhook delivery only. It also keeps the top-level `events` capability from the draft that OpenAI's guide follows. A client that sends the `Mcp-Name` header or declares the extension gets the final error codes and a `webhook-id` of its own on each delivery; any other gets the draft's codes and a `webhook-id` equal to the `eventId`, as OpenAI's guide asks. There are `events/list`, `events/subscribe`, and `events/unsubscribe`, and ten reminder and list events, delivered as signed webhooks. It's implemented and tested, but no client we've tried can subscribe yet, so the Codex workspace hides it. See the [Events notes](notes/events-2026-09-30.md).

Tools are listed in a fixed order to support prompt caching. The server was verified against the official MCP Python SDK 2.2 client in modern and legacy modes over both transports, and against Claude Code and Codex.

## Reference

Commands:

| Command | Purpose |
| --- | --- |
| `remctl mcp serve` | Run the stdio server (what apps launch) |
| `remctl mcp` | In Terminal, the same as `status`. Launched by an app, it serves, so older configs that name plain `remctl mcp` keep working |
| `remctl mcp serve --http [--port N]` | Run the HTTP endpoint on loopback (what the LaunchAgent runs) |
| `remctl mcp install [CLIENT …]` | Connect apps; `tailscale` only when named, with `--https-port N` for another tailnet port |
| `remctl mcp uninstall [CLIENT …]` (or `remove`) | Disconnect apps or stop the tailnet endpoint |
| `remctl mcp status` | Which apps are connected, and the endpoint state |
| `remctl mcp config [--format …]` | Snippets: `command`, `json`, `toml`, `claude-code`, `codex`, `hermes`, `tailscale` |
| `remctl mcp token [--rotate]` | Print or rotate the endpoint token |
| `remctl mcp bundle [--output PATH] [--open]` | Build the Claude Desktop extension |

All accept `--json`.

Files:

| Path | Purpose |
| --- | --- |
| `~/.config/remctl/mcp-http.json` | Endpoint port, token, and Tailscale identity (mode 0600) |
| `~/Library/LaunchAgents/net.macstories.remctl.mcp-http.plist` | Endpoint service |
| `~/Library/Logs/remctl-mcp-http.log` | Endpoint log |
| `~/Downloads/RemCTL.mcpb` | Default bundle output |

Set `REMCTL_MCP_DEBUG=1` in the client's environment for a per-request trace on stderr.

## Troubleshooting

- **`claude mcp list` says Failed to connect.** Run `remctl mcp config --format command` and execute that command in a terminal. It should wait silently; press Control-D to exit. A traceback means the CLI itself is broken: run `remctl doctor`.
- **Tools work in Claude Code but Claude Desktop shows nothing.** Quit and reopen Claude Desktop after `remctl mcp install claude-desktop`, or install the `.mcpb` bundle.
- **Antigravity shows no RemCTL tools.** Run `remctl mcp status`. If it says `connected, but turned off`, run `agy mcp enable remctl`, then start a new session.
- **`doctor` says the connection points at a different path.** RemCTL moved, for example to a new `PREFIX`. Run `remctl mcp install` again.
- **`doctor` says a connection starts a missing or versioned Python.** The app was registered with a Python path that no longer exists, or with a versioned Homebrew path that `brew upgrade` will remove. Run `remctl mcp install` again. For the tailnet service, run `remctl mcp install tailscale`.
- **`doctor` names a file to update.** The stale connection lives in one project, and a plain `remctl mcp install` would add a user-wide one instead of fixing it. Update the `remctl` entry in that file; `remctl mcp config --format project-json` (or `project-toml` for Codex) prints one that works for everyone who opens the project.
- **A tool reports that the Capability Host is unavailable.** Call the `doctor` tool or run `remctl doctor` and follow its fix text. The MCP server never bypasses the host.
- **The tailnet endpoint is configured but not serving.** `remctl mcp status` shows which part is down. `remctl mcp install tailscale` repairs the service and the serve mount. `tailscale serve status` lists the mounts.
- **Another device gets 401.** Its saved token differs from the Mac's, usually after a rotation. Print the token with `remctl mcp token` and save it again on that device with `security add-generic-password -U -a remctl -s remctl-mcp-token -w`.
- **An app says its header helper failed.** The Keychain item is missing on that device. `security find-generic-password -s remctl-mcp-token` checks for it; save the token as in step 1.
