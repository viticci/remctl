# RemCTL for Raycast

The Raycast extension in [`raycast/`](../raycast) puts RemCTL in Raycast: views for Today, Upcoming, Flagged, search, and lists, forms for every RemCTL write, a menu bar item, and 27 Raycast AI tools. [`raycast/README.md`](../raycast/README.md) describes the commands. This page covers installing it, and how it works.

## Install from the Store

Install [RemCTL from the Raycast Store](https://www.raycast.com/viticci/remctl). It needs RemCTL 2.8 or later, installed and set up: `remctl doctor` says it's ready. See [Install](../README.md#install). Raycast updates the Store version on its own.

## Install from source

To run your own copy, or try changes before they reach the Store, build it from this repository. You need:

- RemCTL 2.8 or later, installed and set up: `remctl doctor` says it's ready. See [Install](../README.md#install).
- [Raycast](https://www.raycast.com).
- Node.js 22.22.2 or later, with npm. For example, `brew install node`.

Then:

```bash
git clone https://github.com/viticci/remctl.git
cd remctl/raycast
npm ci
npm run dev
```

`npm run dev` builds the extension and adds it to Raycast as a development extension; its commands appear in root search right away. Press Ctrl-C to stop it when Raycast shows the commands. The extension stays installed and keeps working after you stop it.

**Update:** in `remctl/raycast`, run `git pull`, `npm ci`, and `npm run dev` again.

**Remove:** uninstall RemCTL in Raycast Settings → Extensions.

**Moving to the Store version:** remove the development copy first, so Raycast doesn't show two sets of RemCTL commands, then [install RemCTL from the Store](https://www.raycast.com/viticci/remctl).

The extension looks for `~/.local/bin/remctl`, then `~/bin/remctl`. If RemCTL is somewhere else, set **RemCTL Path** in the extension's preferences. The commands show a setup screen until RemCTL is found and ready.

## Publish to the Raycast Store

From `raycast/`, `npm run lint` and `npm run build` must pass. `npm run publish` then opens a pull request against [raycast/extensions](https://github.com/raycast/extensions) as the signed-in GitHub user. Raycast reviews it and publishes the extension when it's merged. The first version was merged on 2026-12-03 as [raycast/extensions#34299](https://github.com/raycast/extensions/pull/34299) and is live at [www.raycast.com/viticci/remctl](https://www.raycast.com/viticci/remctl). Every later release is another `npm run publish`. If someone else changed the extension in that repository, run `npx @raycast/api@latest pull-contributions` first.

Store screenshots live in `raycast/metadata/`: 2000 × 1250 PNGs, at most six, with demo data only.

## How it talks to RemCTL

- **Writes** run the installed CLI: `python remctl <command> ... --json`. RemCTL keeps every rule (date parsing, private writes, verification, batch semantics). The extension never reimplements them.
- **Reads** use one call, `remctl workspace --request '{"view":"all"}'`. It returns every active reminder (hydrated with notes, links, alarms, recurrence, attachments, subtasks), every list with its count, every section, smart lists, and the sidebar counts, in about 0.4 s. Today, Upcoming, Flagged, Urgent, Overdue, list views, and search are all derived from that snapshot in memory.
- **Snapshot cache.** The snapshot lives in Raycast's `Cache`, which every command of the extension shares. A command renders from the cache on its first frame, then revalidates once. Writes update the snapshot optimistically, so the row changes before the CLI returns, and roll back on failure.
- **Ordered list views** (Reminders' manual order and sections) use a per-list workspace query, cached per list.
- **Python.** Raycast runs with a minimal PATH, and macOS's `/usr/bin/python3` is 3.9. The extension uses, in order: a preference override, the protected Python the Capability Host records in its bundle, then Homebrew's `python3`.
- **List artwork.** `remctl-list-artwork --thumbnails` renders the real Reminders list badges (color plus symbol or emoji) in ~70 ms. PNGs are cached in the extension's support folder and used as list icons.

Coupling to note: `workspace` is RemCTL's internal read API for its desktop clients. The extension lives in this repo, so it is a first-party client of that contract, the same as the Codex workspace.

## Raycast features and where they go

| Raycast feature | Use |
| --- | --- |
| View commands (List, Detail, Form) | Today, Upcoming, Flagged, Search, My Lists, Recently Deleted, Templates, Tags, Status, Add Reminder |
| List detail pane, metadata, tag lists | Reminder inspector: list badge, section, due, repeat, alarms, early reminder, tags, links, notes, subtasks |
| Search bar dropdown | Switch view (Today, Upcoming, Flagged, Urgent, All, a list, a smart list) without leaving the command |
| Action panel, submenus, `Keyboard.Shortcut.Common` | Complete, schedule, priority, flag, urgent, move to list or section, reorder, nest, copy, delete |
| `Action.PickDate` | Reschedule from the action panel |
| Forms with drafts, validation (`useForm`), pickers | Add and edit reminders, lists, smart lists, sections, groups, templates, import |
| No-view commands with arguments and fallback text | Quick Add from root search, with `#tag`, `!priority`, `@list` syntax |
| Menu bar command with background refresh | Today count and items; click to complete, ⌥-click to open |
| `launchCommand` | Writes refresh the menu bar right away |
| `Action.CreateQuicklink`, deeplinks | Quicklink straight to a list |
| Browser Extension API | Remind Me About This Tab (rich link) |
| `getSelectedText` | Selection as a reminder |
| Toasts with undo, HUD, `confirmAlert` | Feedback and undo for every write; confirmation for deletes |
| AI tools with confirmations | One tool per RemCTL capability; every write confirms through Raycast, which offers Always Allow per tool; deletions use the destructive style |
| AI instructions and evals (`ai.yaml`) | Id, date, and list rules; evals double as suggested prompts |
| AI mention search and resource provider | `@` a reminder or a list in AI Chat |
| Agent Skills (`ai.skills`) | A bundled Daily Review skill |
| `AI.ask` in UI | Break a reminder into subtasks |
| Preferences | Python path, default list, menu bar style, private features |

## Command map (every write)

| RemCTL | Raycast UI | AI tool |
| --- | --- | --- |
| `add` (all options) | Add Reminder form, Quick Add, Remind Me About This Tab | `create-reminder` |
| `import` | Import Reminders form | `add-multiple-reminders` |
| `edit` (all options) | Edit form; Schedule, Priority, Move, Section submenus | `update-reminder` |
| `done`, `undone` | ↵ toggles, batch from menu bar | `set-completion` |
| `flag`, `unflag` | ⌘⇧F | `update-reminder` (flagged) |
| `delete` | ⌃X with confirmation | `delete-reminders` |
| `restore` | Recently Deleted → Restore to list | `restore-reminder` |
| `reminder-move` | Move Up/Down, Indent/Outdent in list views | `move-reminder` |
| `list-create`, `list-edit`, `list-rename`, `list-pin`, `list-unpin`, `list-delete` | My Lists: New List, Edit List, Pin, Delete | `create-list`, `update-list`, `delete-list` |
| `section-create`, `section-rename`, `section-delete` | List view: Manage Sections | `manage-section` |
| `group-create`, `group-edit`, `group-delete` | My Lists: New Group, Edit Group | `manage-list-group` |
| `smart-list-create`, `smart-list-edit`, `smart-list-delete` | Smart list form | `manage-smart-list` |
| `template-create`, `template-apply`, `template-delete` | Templates command, Save List as Template | `manage-template` |
| `export` | Export List action | — |

Reads for AI: `get-reminders` (today, upcoming, overdue, flagged, urgent), `search-reminders`, `get-lists`, `show-list`, `get-list-details`, `get-reminder`, `get-smart-lists`, `get-templates`, `get-tags`, `get-recently-deleted`, `lookup-location`, `get-stats`.

Private features (`--private`) are added automatically when a field needs them, and hidden entirely when the preference is off.
