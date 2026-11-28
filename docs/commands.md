# Command Guide

`remctl --help` prints the full reference. `remctl <command> --help` prints one command. Data commands are also available through MCP. Prefer a dedicated tool where one exists; `run` handles the rest and refuses setup and interactive commands. See [mcp.md](mcp.md).

## Reading

```bash
remctl today                  # due today plus overdue
remctl today --no-overdue
remctl upcoming               # today plus 7 days
remctl upcoming 14
remctl overdue
remctl flagged
remctl urgent
remctl lists
remctl groups
remctl group-info "Writing"
remctl smart-lists
remctl templates
remctl template-info "Rome: Things To See"
remctl show Shopping          # one list, in Reminders' display order
remctl show --list-id 153
remctl show Work --completed
remctl show Family -v
remctl search "milk"          # titles, notes, and saved links; active reminders
remctl search "milk" --completed
remctl search "macstories.net" --list Work
remctl search "invoice" --list-id 153 --limit 50 --offset 50 --json
remctl info 23880             # everything about one reminder
remctl subtasks 23880
remctl sections
remctl tags
remctl sharees Shopping       # people you can assign to in a shared list
remctl list-info Shopping     # one list, its section ids, and its sharees
remctl stats
```

`search` matches titles, notes, and saved rich links. It ignores case and accents, so `cafe` finds `Café`, and `%`, `_`, and `\` are ordinary characters. `--list NAME` or `--list-id ID` limits it to one list; if several lists share a name, the command stops and prints their ids. Results are newest first, 100 per page. With `--json` and no paging option, the output is a plain array, and stderr warns when more matches exist. `--limit N` (1 to 500) or `--offset N` switch `--json` to a page: `{"items", "count", "total", "offset", "limit", "hasMore", "nextOffset"}`. Pass `nextOffset` as the next `--offset` until `hasMore` is false. A query that starts with `-` needs a separator: `remctl search -- -urgent`.

`show <list>` follows the manual order stored by Reminders. `show <group>` reads every child list and applies each list's own order. A reminder that has not entered the ordering record yet is shown after the ordered ones.

`upcoming DAYS` accepts 1 to 3650. The window starts today: `upcoming 1` is today and tomorrow.

## Output formats

```bash
remctl today                  # human output
remctl today --json           # machine output
remctl --format table upcoming 14
remctl show Work --format table
NO_COLOR=1 remctl today
```

Human output shows `#ID` for each reminder, colored with its list color when RemCTL can read it. Marks: `!!!`, `!!`, `!` for priority; `⚑` for flagged; `⏰` for urgent (macOS 26); `↻ weekly Mon, Wed` for recurrence; `🥕` for Groceries lists; `🔗` at the end of a line when the reminder has a rich link and `🌄` when it has an image attachment. Human output strips terminal control characters from Reminders text.

`--format table` works on `today`, `upcoming`, `overdue`, `flagged`, `urgent`, `lists`, `groups`, `show`, and `search`, before or after the command name. `export --format json|csv` is different: it picks a file format.

JSON keeps the raw values and adds fields human output cannot show:

```json
{
  "id": 23880,
  "title": "Standup",
  "list": "Work",
  "completed": false,
  "flagged": false,
  "urgent": false,
  "priority": "none",
  "dueDate": "2026-05-05T09:00:00",
  "displayDate": "2026-05-05T08:45:00",
  "allDay": false,
  "alarms": [{"type": "relative", "relativeOffset": -900, "relativeOffsetMinutes": -15, "label": "15 minutes before due date"}],
  "earlyReminder": {"unit": "minutes", "count": -15, "value": 15, "direction": "before", "label": "15 minutes before"},
  "recurrence": {"frequency": "weekly", "interval": 1, "daysOfWeek": [2, 4, 6]},
  "attachments": [{"filename": "mockup.png", "type": "image", "path": "/Users/you/Library/Group Containers/group.com.apple.reminders/Container_v1/Files/Account-ABCD/Attachments/<sha512>.png", "resolved": true, "uti": "public.png", "width": 1200, "height": 800}],
  "deepLink": "x-apple-reminderkit://REMCDReminder/…"
}
```

- `id` is RemCTL's numeric id. Pass it to `info`, `edit`, `done`, `undone`, `delete`, `link`, `open`, and `subtasks`.
- `dueDate` is the real due date. For an all-day reminder (`allDay: true`) it is midnight of that day, such as `2026-09-30T00:00:00`, in every time zone. `displayDate` appears when Reminders shows the reminder at another time than `dueDate`, for example because an alarm at a fixed date and time is still set to the old time. Reminders.app lists and labels the reminder at `displayDate`, so `today`, `overdue`, `upcoming`, and human output place it there too. `dueDate` stays the due date.
- `alarms` lists EventKit alarms (`relative`, `absolute`) and location alarms (`type: "location"` with a `location` object).
- `earlyReminder` is Reminders' Early Reminder, a private field separate from alarms.
- `recurrence` decodes the stored rule. Weekdays pinned to a week of the month appear as `daysOfWeekDetailed` entries with `weekNumber`.
- `attachments` appears only when a reminder has attachments. `path` is the file inside Reminders' protected container as verified by the host, or `null` with `resolved: false` when the file was never downloaded to this Mac. The path is information, not a promise that your process can open the file.
- `info --json` adds notes, section, tags, subtasks with their own attachments, the shared-list `assignment`, and the private rich-link `url`.

### Limited reads through EventKit

`show`, `search`, `today`, and `upcoming` accept `--via-eventkit`. This reads through EventKit instead of the database and does not need Full Disk Access. RemCTL never chooses it on its own.

```bash
remctl today --via-eventkit --json
```

The JSON is a wrapper: `{"source": "eventkit", "fidelity": "limited", "idWarning": "…", "items": [...]}`. Items have `eventKitId`, which is an EventKit identifier, not a RemCTL numeric id. Never pass it to a numeric-id command. This mode has no sections, tags, rich links, urgent state, list ids, table output, smart-list or template internals. When no list is named, it reads iCloud reminders only.

## Recently Deleted

```bash
remctl deleted --json
remctl deleted --limit 50 --offset 50 --json
remctl info 23880 --include-deleted --json
remctl restore 23880 --list Work --private --json
remctl restore 23880 --list-id 153 --private --json
```

`deleted` asks Apple's Recently Deleted view for recoverable reminders from the last 30 days. It does not treat every deleted database row as recoverable. This needs a supported account and macOS version; an unavailable query fails without falling back to old deletion records.

JSON always returns `{items, count, total, offset, limit, hasMore, nextOffset}`. Pages count parents, with their deleted subtasks nested under `subtasks`. Each item has `deleted: true`, `recoverable: true`, and `restoreId`, the numeric parent ID to recover. `list` can be null because deletion clears the original list. RemCTL does not infer a deletion date or recovery deadline from the last modification time.

`info --include-deleted` checks active reminders first, then Recently Deleted. Deleted details contain the saved title, notes, dates, identity, and subtask hierarchy; they are not a complete export of private metadata. Other reads still exclude deleted reminders.

`restore` requires an explicit destination list in the same account and `--private`. It restores one parent and its subtasks through ReminderKit, then checks every ID and parent relationship before reporting `verified: true`. A subtask must be recovered with its `restoreId`. The command preserves identity rather than creating a replacement. If that ID is already active in the requested list, it returns `already_restored` without writing or claiming that former subtasks were recovered; it never moves an active reminder to another list.

For `restore_unconfirmed`, inspect `info ID --include-deleted --json` and `deleted` before retrying: a write may already have happened. RemCTL does not permanently purge Recently Deleted. Apple can expire or remove items between a read and a restore. [Apple's recovery documentation](https://support.apple.com/guide/reminders/remna83c9566/mac).

## Creating

```bash
remctl add "Buy milk"
remctl add "Review PR" -l Work
remctl add "Write column" -l "Weekly 513"      # resolves "🗓️ Weekly 513" when unambiguous
remctl add "Write column" --list-id 156
remctl add "Call dentist" -d tomorrow           # all-day
remctl add "Team meeting" -d "next monday at 3pm"
remctl add "Deploy" -d +3d -p high
remctl add "Pay rent" -d 2026-06-01 -f          # flagged
remctl add "Check app" --url https://example.com
remctl add "Standup" -d "tomorrow 09:30" --recurrence "weekly mon,wed,fri" --alarm 15m
remctl add -- "-Title that starts with a dash"
```

Options: `-l/--list`, `--list-id`, `-n/--notes`, `-d/--due`, `-p/--priority high|medium|low`, `-f/--flag`, `-t/--tags`, `--url`, `--recurrence`, `--alarm`, and the `--private` options described under [Private metadata](#private-metadata).

Without `--private`, `--url` is appended to the notes and `-t/--tags` adds `#hashtags` to the title. With `--private` they become a synced rich link and synced tags.

`-f/--flag` sets the flag after the reminder is created, the same way `flag` does (see [Flags](#flags)). If that step fails, the reminder still exists; the command prints a warning and `--json` adds `"warnings": ["flag_not_set: …"]`.

With `--json`, `add` prints `{"status": "created", "id": "<uuid>", "numericId": 32308, "title": "…"}`. Use `numericId` for follow-up commands. `resolvedList` appears when the list name was matched loosely.

### Due dates

| Input | Meaning |
| --- | --- |
| `2026-04-15` | All-day |
| `2026-04-15 14:00` | Timed |
| `today`, `tomorrow`, `+3d`, `+1w`, `next friday`, `eow` | All-day |
| `+2h`, `eod`, `tonight at 11`, `Friday at 15:00`, `next monday at 3pm`, `tomorrow 09:30` | Timed |
| `clear` (edit only) | Remove the due date; `--alarm clear` removes alarms. A repeating reminder must keep its due date, so `edit` refuses with `repeating_reminder_requires_due_date` and changes nothing. |

Date-only input creates an all-day reminder; input with a time creates a timed reminder. If `-d` cannot be parsed, `add` and `edit` stop before writing. With `--json`, the error is `{"status": "error", "code": "invalid_due_date", …}` on stderr with accepted examples. Natural-language phrases beyond this table need the optional `parsedatetime` package; prefer `YYYY-MM-DD HH:MM` in scripts.

### Recurrence

```bash
remctl add "Daily journal" -d tomorrow --recurrence daily
remctl add "Weekly report" -d tomorrow --recurrence weekly
remctl add "Pay rent" -d tomorrow --recurrence monthly
remctl add "Annual review" -d tomorrow --recurrence yearly
remctl add "Standup" -d "tomorrow 09:30" --recurrence "weekly mon,wed,fri"
remctl add "Invoices" -d tomorrow --recurrence "monthly 1,15"
remctl add "Sprint review" -d tomorrow --recurrence "monthly 4th-fri"
remctl add "Payday check" -d tomorrow --recurrence "monthly last-fri"
remctl add "Deep clean" -d tomorrow --recurrence "daily x2"
remctl edit 23880 --recurrence "monthly x2 last-fri"
```

A repeating reminder needs a due date: Reminders will not save one without it. Rules: a frequency (`daily`, `weekly`, `monthly`, `yearly`); an optional interval `xN` (1 to 999) right after it; for weekly, a weekday list; for monthly, day numbers or ordinal weekdays (`1st-mon`, `3rd-mon`, `4th-fri`, `last-fri`, `-1-fri` down to `-5-fri`). Ordinal weekdays cannot be mixed with day numbers. The suffix must match the number (`4st-fri` is rejected). Prefer `last-fri` to `5th-fri`: EventKit skips months without a fifth Friday. Recurrence and normal alarms are EventKit features and never need `--private`.

Read-back: JSON has a `recurrence` object; human output shows `↻ monthly 4th Fri` or `↻ every 2 months 4th Tue`. A series limited to N occurrences shows `, 5 times`.

### Alarms

`--alarm 15m`, `1h`, `1d`, or an ISO date creates an EventKit alarm relative to or at a time. A relative alarm counts back from the due date, so it needs one: without a due date, `add` and `edit` stop with `relative_alarm_requires_due_date`. An ISO date works without a due date. `edit ID --alarm clear` removes normal alarms. Alarms appear in `info --json` under `alarms`.

Early Reminders are different: they are Reminders' private "early reminder" setting and require `--private --early-reminder 15m|1h|2d|1w|1mo|clear`. Setting one needs a due date.

Location alarms use `edit ID --private --location-title "Apple Park" --latitude 37.3349 --longitude -122.0090 [--radius 200] [--proximity arriving|leaving]`. The `--private` guard is deliberate, but the write itself goes through EventKit. One location alarm per reminder; a new one replaces the old one. `--address` is not supported.

## Editing

```bash
remctl edit 23880 --title "New title"
remctl edit 23880 -n "Notes"
remctl edit 23880 -d "next friday" -p medium
remctl edit 23880 -d clear
remctl edit 23880 -l Work                   # move to another list
remctl edit 23880 --list-id 156
remctl edit 23880 --recurrence "weekly mon,wed"
remctl edit 23880 --recurrence clear        # stop repeating (also none or never)
remctl edit 23880 --alarm 1h
remctl done 23880
remctl done 23880 --date 2026-05-27
remctl done 23880 --date "2026-05-27 09:30"
remctl done 23880 23881 23882               # a batch of up to 50 ids
remctl undone 23880
remctl flag 23880
remctl unflag 23880
remctl delete 23880                         # asks first
remctl delete 23880 --force                 # required with --json or without a terminal
remctl delete 23880 23881 --force --json
```

`edit --json` reports `status: "updated"`, the numeric `id`, and the title. With no changed fields, it returns `status: "unchanged"` and `code: "nothing_to_update"`.

Without `--private`, `edit ID --url URL` appends the URL to existing notes, unless the notes already contain that exact URL as a separate word, so a repeated edit does not add it twice. If `--notes` is also supplied, it replaces the notes before the URL is appended. `--notes ""` clears the notes.

Rescheduling: when every alarm is an absolute alarm at the old due time, `edit -d` moves all copies to the new time, so the time shown in Reminders follows the due date. A date-only target removes those alarms instead of moving them to midnight. An explicit `--alarm` takes precedence. `edit -d clear` removes matching alarms. Other alarm configurations are left alone.

Moving between lists: `edit -l` and `edit --list-id` use EventKit and keep the id. Three kinds of move copy the reminder instead: a move into a shared list, a move of a parent reminder with subtasks, and a pure move that EventKit rejects with ReminderKit error `-3002` or another container rejection. RemCTL copies the reminder and its subtasks into the destination through ReminderKit, then deletes the original only after the copy's title, notes, due and display dates, time zone, completion, priority, flag, urgent state, rich links, and each subtask read back the same in the destination. The JSON then has `"method": "clone-delete"`, `oldId`, the new `id`, and `subtasksMoved`; continue with the new `id`. If the copy doesn't match, the command fails with `list_move_copy_unverified`, keeps the original, and reports `oldId` and the copy's `newObjectUUID`: inspect both before retrying. If the original's subtasks can't be read, it fails with `list_move_source_unverified` before writing anything. A copying move can't be combined with other edits and fails with `list_move_requires_separate_edit`: move first, then edit the new `id`. `lists --json` reports each list's `sharingStatus` (0 when the list isn't shared).

`done --date WHEN` records a specific completion time, also on an already completed reminder. `WHEN` must be `YYYY-MM-DD` or `YYYY-MM-DD HH:MM`. Recurring reminders reject `--date`; plain `done` advances the series.

Batches: `done`, `undone`, and `delete` accept up to 50 numeric ids. RemCTL looks up every id before the first write, writes each reminder once even if its id repeats, and never writes a missing id. `delete` asks once for the whole batch, listing each reminder; with `--json` it needs `--force`. The `--json` result looks like this:

```json
{"status": "partial", "operation": "done", "requested": [1, 2, 1, 999],
 "succeeded": [1, 2], "failed": [999], "uncertain": [], "duplicatesIgnored": [1],
 "results": [{"id": 1, "status": "completed", "title": "…", "list": "Work"}, …,
             {"id": 999, "status": "not_found", "code": "reminder_not_found", "message": "#999 not found"}]}
```

`status` is the operation's usual status when every id succeeded, `failed` when nothing changed, and `partial` when some ids changed or may have; the exit code is 1 unless every id succeeded. `failed` lists every id that was not changed, including skipped ones. An id under `uncertain` may have changed: a write timed out or crashed after it could have saved. Check it with `info` before retrying.

Completing a repeating reminder advances it by one occurrence. RemCTL retries a completion through its AppleScript fallback only when the bridge reported that it saved nothing; after a timeout or crash it reports `completion_uncertain` instead, for a single `done` as well as in a batch.

A batch stops after the first write that is uncertain or whose bridge call timed out, because the next ones would likely stall too, and it starts no write after 60 seconds. Ids it did not reach are `skipped` and were not changed. List every id before the options. `--batch` gives a single id the batch result shape.

Every destructive command (`delete`, `list-delete`, `section-delete`, `group-delete`, `smart-list-delete`, `template-delete`) asks for confirmation on a terminal. With `--json`, or when stdin is not a terminal, it requires `--force`. Without it, nothing is written, stdout stays empty, stderr gets `{"status": "error", "code": "confirmation_required", …}`, and the exit code is 1.

### Flags

`flag` and `unflag` write the real flag without changing priority. They use the private ReminderKit helper, which does not open Reminders.app, and fall back to Reminders automation (AppleScript), which opens it, only when the helper is unavailable or its write fails. Reminders nested in groups work.

- Success under `--json`: `{"status": "flagged", "id": 23880, "title": "…"}` or `"unflagged"`.
- Failure: exit 1 and, under `--json`, `{"status": "error", "code": "applescript_flag_failed", "id": 23880, "message": "…"}` on stderr. The AppleScript fallback failed too, so the flag state is unconfirmed: read it back with `info` before retrying. Usual causes: the host lacks Automation access (error -1743), or Reminders did not respond within 120 seconds.
- `edit ID --private --flagged` and `--no-flagged` write the same state through ReminderKit only, with no fallback.

## Reminder ordering

```bash
remctl reminder-move 23880 --before 23881 --private
remctl reminder-move 23880 --after 23881 --private
remctl reminder-move 23880 --first --private
remctl reminder-move 23880 --last --private --json
remctl reminder-move 23880 --before 23881 --smart-list "Focus" --private
remctl reminder-move 23880 --last --smart-list-id 170 --private
remctl reminder-move 23882 --parent 23880 --private
remctl reminder-move 23882 --parent 23880 --after 23883 --private
remctl reminder-move 23883 --first --private
remctl reminder-move 23882 --top-level --private --json
```

`reminder-move` changes the display position without changing the list. It is a private write and requires `--private`. Without a smart-list target, the reminder and the anchor must be in the same list. With `--smart-list` or `--smart-list-id`, RemCTL reorders an unsectioned custom smart list, whose reminders may come from different lists. Sectioned smart lists are refused. The command reads the order back and reports `verified: true`; `show <list> --json` shows the new order.

`--parent ID` makes an existing reminder a subtask of another reminder, as indenting does in Reminders. The reminder keeps its ID, notes, dates, and other details. It goes last among the parent's subtasks unless `--before`, `--after`, or `--first` places it; those anchors must be subtasks of the same parent. `--top-level` turns a subtask back into an ordinary reminder, placed right after its former parent unless a position is given. Placed before or after a top-level reminder, including that default, it also tries to join that reminder's section, so it shows where it was put; `--first` and `--last` leave sections alone. `verified: true` covers the parent and order; if the section step fails, the result carries a `section_not_set` warning. A subtask moved with only a position stays with its parent and is reordered among its siblings. Reminders allows one level of subtasks, so the parent must be a top-level reminder in the same list, and a reminder with subtasks of its own cannot be nested. `--parent` and `--top-level` don't combine with a smart-list target. Success reports `hierarchy` (`nested`, `unnested`, or `reordered`) and `parentId`. `subtasks ID` lists subtasks in the order Reminders shows them.

## Lists

```bash
remctl lists
remctl lists --json
remctl list-symbols                        # the 71 official Reminders icon names
remctl list-symbols --preview              # HTML contact sheet with the real icons
remctl list-create "Project X" --color blue
remctl list-create "Project X" --color orange --private --symbol education3
remctl list-create "Cold Ideas" --color cyan --private --emoji 🥶
remctl list-create "Groceries" --private --groceries --grocery-locale en_US
remctl list-create "Ideas" --private --group Writing
remctl list-edit "Project X" --private --color '#FF8D28' --symbol education3
remctl list-edit --list-id 144 --private --emoji 📌
remctl list-edit "Shopping" --private --groceries --grocery-locale it_IT
remctl list-edit "Shopping" --private --standard
remctl list-pin "Project X" --private
remctl list-unpin --list-id 144 --private
remctl list-rename "Project X" "Project Y"
remctl list-rename --list-id 144 --new-name "Project Y"
remctl list-delete "Project Y" --force
```

`list-create --json` reports the new list's numeric `id`. If the new list is not visible yet, it adds a `list_id_unavailable` warning instead.

`list-create --color NAME` uses EventKit and accepts Reminders color names (`red`, `orange`, `yellow`, `green`, `blue`, `purple`, `brown`, `gray`, `cyan`, `teal`). Exact `#RRGGBB` colors, official icon names, emoji badges, Groceries mode, and pin state are private metadata and need `--private`.

`--symbol` accepts only the official icon names from `list-symbols`, because Reminders draws unknown names as the default icon. Use `--emoji` for any emoji.

`list-pin` and `list-unpin` also accept smart lists by name or `--smart-list-id`. Pinning built-in smart lists works only on macOS versions whose ReminderKit exposes the generic smart-list fetch; other versions fail before saving.

`lists --json` includes `listType`, `isGroup`, `isGroceries`, `color`, `badge`, `pinned`, group `children`, and each child list's `group`.

### List names and ids

A list can be named positionally or with `-l/--list`, or targeted exactly with `--list-id`. Names resolve in three passes: exact, case-insensitive, then normalized (ignoring decorative punctuation and emoji, so `Weekly 513` matches `🗓️ Weekly 513`). If more than one list matches, the command stops and prints the candidate ids. Passing both a name and `--list-id` is an error. This applies to `show`, `search`, `add`, `edit`, `link`, `export`, `list-info`, the `section-*` commands, `list-edit`, `list-pin`, `list-unpin`, `list-rename`, `list-delete`, and the smart-list `--include-list-id` filter.

Write commands that need a real list reject a group and name the child lists you can target instead.

## Groceries lists

Reminders stores Groceries lists as ordinary lists with private grocery metadata. `lists --json` reports `listType: "groceries"`, `isGroceries`, and `grocery.locale`. Human output marks them with `🥕` and gives known sections their category emoji (`🥛 Dairy, Eggs & Cheese`, `🥬 Produce`). `show --json` includes `sectionEmoji`.

```bash
remctl list-create "Groceries" --private --groceries --grocery-locale en_US
remctl list-edit "Shopping" --private --groceries --grocery-locale it_IT
remctl list-edit "Shopping" --private --standard
remctl add "Milk" -l Groceries --private --grocery
remctl edit 23880 --private --grocery
```

`add --private --grocery` creates the reminder, waits for Reminders' own sorter, checks the section, and only uses the private categorizer when the item was not sorted. The result reports `source: "reminders_auto"` in the automatic case.

## Sections

```bash
remctl sections
remctl section-create "Research" -l Projects --private
remctl section-rename "Research" --new-name "Reading" -l Projects --private
remctl section-delete "Reading" -l Projects --private --force
remctl add "Paper" -l Projects --private --section Research
remctl add "Paper" -l Projects --private --new-section Reading
remctl edit 23880 --private --section-id DCD255E2-7CF5-4B45-9566-3F9A5D84AFA8
remctl edit 23880 --private --smart-list "Flagged Tasks" --section "Next Up"
remctl edit 23880 --private --smart-list-id 170 --section-id 5C1E0A44-2D7B-4F0E-9B61-0F2B7E0D9A11
remctl edit 23880 --private --no-section
remctl edit 23880 --private --smart-list "Board" --no-section
remctl section-create "Doing" --smart-list "Board" --private
remctl edit 23880 --private --smart-list "Board" --new-section "Waiting"
remctl show --smart-list "Board" --json
```

Section commands are private writes. Create and rename refuse duplicate names in the same list. `--section` resolves by name; if a list has two sections with the same name, RemCTL uses the one that is not empty when exactly one qualifies, otherwise ask for `--section-id`. Verify with `sections --json` or `show <list> --json`.

`--no-section` takes a reminder out of its section, back to the unsectioned part of the list, as dragging it does in Reminders. It changes only that reminder; the section stays. It can't be combined with `--section`, `--section-id`, or `--new-section`. RemCTL reads the change back and reports `verified: true`. A reminder that isn't in a section reports `"status": "unchanged"` with `"reason": "not_in_section"`.

Custom smart lists have sections of their own, separate from the sections of the lists their reminders come from. `--smart-list NAME` or `--smart-list-id ID` makes `--section` or `--section-id` name a section of that smart list instead of the reminder's list; without it they always mean the reminder's list. `smart-lists` shows each custom smart list's sections and their ids. A name that two sections of the smart list share fails before writing and prints both ids. RemCTL reads the membership back from the smart list and reports `verified: true`. It does not check that the reminder matches the smart list's filter: if it doesn't, Reminders won't show it there. Needs helper protocol 4.

With `--smart-list`, `--new-section` creates the section in the smart list, after its others, and puts the reminder there, and `--no-section` takes the reminder out of the smart list's section. `section-create --smart-list NAME` (or `--smart-list-id ID`) creates an empty one. These need helper protocol 5.

To read a board back, `info --json`, `subtasks --json`, and `export --format json` report `smartListSections`: one entry per custom smart list whose section the reminder is in, with `smartListId`, `smartList`, `sectionId`, and `section`, or an empty array. `show --smart-list NAME` (or `--smart-list-id ID`) lists the reminders that match a custom smart list's filter, grouped by its sections in order, with the rest under `Other`; `--json` returns `sections`, each with `id`, `name`, and `reminders`.

## List groups

Groups are containers for lists, not for reminders.

```bash
remctl groups
remctl group-info Writing --json
remctl show Writing                         # reads every child list
remctl group-create "Writing" --private --add-list Editorial --add-list-id 137
remctl list-create "Ideas" --private --group Writing
remctl group-edit "Writing" --private --new-name "Drafts"
remctl group-edit "Writing" --private --add-list Ideas --remove-list Socials
remctl group-edit "Writing" --private --move-list Ideas --before-list Editorial
remctl group-edit "Writing" --private --move-list-id 137 --last
remctl group-delete "Drafts" --private --force
```

`groups` and `group-info` report active, completed, and total reminder counts per child list. `show <group> --format table` prints one table per child list; with `--completed` the date column shows completion times. Group writes are private and move only list containers; reminders stay where they are. `group-delete` detaches the child lists first, then removes the empty group. Verify with `group-info --json`, `lists --json`, or `show <group> --json`.

## Smart lists

```bash
remctl smart-lists --json
remctl smart-list-create "Flagged Review" --private --flagged
remctl smart-list-create "High Priority" --private --priority high
remctl smart-list-create "Any Tag" --private --any-tag
remctl smart-list-create "#remctl Today" --private --tags remctl --date today
remctl smart-list-create "Priority or Today" --private --match any --priority high,medium --date today
remctl smart-list-create "Projects Today" --private --include-list Projects --date today --date-today-include-past-due
remctl smart-list-create "Near Home" --private --location-title Home --latitude 41.9 --longitude 12.5 --radius 100 --proximity enter
remctl smart-list-create "Due Before June 1" --private --date-range 2026-05-16,2026-05-31 --color red --emoji 📆
remctl smart-list-edit "Priority or Today" --private --priority high
remctl smart-list-edit --smart-list-id 170 --private --filter-json @filter.json
remctl smart-list-delete "Flagged Review" --private --force
```

`smart-lists` is read-only. It reports built-in and custom smart lists with numeric id, `objectUUID`, type, `pinned`, `pinnedDate`, and a decoded filter summary. Custom smart lists also list `sections`, each with the `id` that `--smart-list-id ID --section-id` takes. A filter RemCTL cannot decode becomes an `error` field instead of failing the command.

The write commands are private. They support the filters that Reminders reliably shows after this write path:

| Filter | Options |
| --- | --- |
| Any tag | `--any-tag` |
| Selected tags | `--tags a,b`, optional `--tag-match all|any` |
| Date | `--date any|today`, `--date-today-include-past-due`, `--date-on`, `--date-before`, `--date-after`, `--date-range START,END` |
| Time of day | `--time morning|afternoon|evening|night` |
| Priority | `--priority high`, or a comma list for "any of". `--priority none` is No Priority |
| Flag | `--flagged` |
| Vehicle | `--vehicle connected` |
| Location | `--location-title`, `--latitude`, `--longitude`, `--radius`, `--proximity enter|leave` |
| One list | `--include-list NAME` or `--include-list-id ID` |
| Combination | `--match all|any` |

Appearance: `--color`, `--symbol`, `--emoji`.

Rejected before saving, because Reminders shows zero filters for them: untagged, no date, relative date, no time, vehicle disconnected, list exclusions, and more than one included list. Do not build "all of these lists" smart lists this way.

`--filter-json` accepts raw Reminders filter JSON or `@path` for advanced cases. It is still validated; invalid date strings are rejected. `--match` and `--tag-match` only change how other filters combine, so an edit with only those flags is an error. `smart-list-edit` and `smart-list-delete` target custom smart lists by exact name or `--smart-list-id` and never touch built-in ones.

Verify with `smart-lists --json`: the target's `objectUUID`, the decoded filter, `filter.supported`, and `minimumSupportedVersion` `20220430`. Verify pin state with `pinned` and `pinnedDate` there, not with `lists --json`.

## Templates

```bash
remctl templates --json
remctl template-info "Rome: Things To See" --json
remctl template-info --template-id 2 --json
remctl template-create "Packing Template" --from-list Packing --private --json
remctl template-create "Archive Template" --from-list-id 144 --include-completed --private
remctl template-apply "Packing Template" --private --json
remctl template-apply --template-id 2 --private
remctl template-delete "Packing Template" --private --force
```

Templates are saved lists. `templates` and `template-info` are read-only and report ids, `objectUUID`, item and section counts, dates, badges, saved reminders, and any existing public link. The write commands are private and work on whole lists: `template-create` saves an entire list (add `--include-completed` to keep completed items), `template-apply` creates a new list from a template, and `template-delete` removes the saved template only. RemCTL does not edit single reminders inside a template and does not create or revoke iCloud template links.

Verify with `templates --json` or `template-info`; after `template-apply`, with `lists --json` and `show <new list> --json`.

## Assignment in shared lists

```bash
remctl sharees Shopping --json
remctl add "Pick up groceries" -l Shopping --private --assign Alex
remctl edit 23880 --private --assign alex@example.com
remctl edit 23880 --private --assign me
remctl edit 23880 --private --unassign
```

`--assign USER` accepts a unique name, an email or phone address, the numeric sharee `id`, the `objectUUID`, or `me`. Names work when unique; scripts should use the address or an id from `sharees --json`. Assignment requires `--private` and a shared list. Verify with `info ID --json` under `assignment`.

## Private metadata

`--private` enables writes that use Apple's private ReminderKit framework through the `remctl-private` helper. They never write the database directly. Apple can change these APIs in any macOS release. [private-metadata.md](private-metadata.md) has the full list, the safety model, and verification steps.

```bash
remctl add "Research" -l Projects --private --url https://example.com -t remctl --section Research
remctl add "Launch assets" -l Projects --private --subtask '{"title":"Export PNG","notes":"Use final crop","due":"tomorrow","url":"https://example.com","tags":["media"]}'
remctl add "Leave now" -l Work --private --urgent
remctl add "Leave early" -l Work -d "today 14:00" --private --early-reminder 15m
remctl edit 23880 --private --url https://example.com -t remctl
remctl edit 23880 --private --set-tags remctl,work
remctl edit 23880 --private --clear-tags
remctl edit 23880 --private --remove-tag stale
remctl edit 23880 --private --subtask "Follow up"
remctl edit 23880 --private --image ~/Desktop/mockup.png
remctl edit 23880 --private --flagged --urgent
remctl edit 23880 --private --early-reminder clear
remctl edit 23880 --private --location-title Office --latitude 37.3349 --longitude -122.0090 --radius 200
remctl add "Buy stamps" --private --location-address "Piazza Navona, Rome" --proximity arriving
remctl location-lookup "Piazza Navona, Rome" --json
```

| Field | Options | Notes |
| --- | --- | --- |
| Rich link | `--url` (add), `--set-url` (replace), `--clear-urls` | A public `http` or `https` host, or an app link such as `obsidian://open?vault=Notes`; loopback, `.local`, private addresses, and `file:`, `javascript:`, `data:`, and file-server schemes are rejected. `--url` adds a link beside any others. `edit --set-url` replaces every rich link with one, and `edit --clear-urls` removes them all. The three can't be combined. |
| Synced tags | `-t/--tags` (add), `--set-tags` (replace), `--clear-tags`, `--remove-tag` (repeatable) | The replace and remove options cannot be combined with each other or with `-t`. |
| Section | `--section`, `--section-id`, `--new-section`, `--no-section`, `--smart-list`, `--smart-list-id` | See [Sections](#sections). |
| When Messaging a Person | `--messaging-contact PHONE_EMAIL_OR_NAME` (repeatable or comma-separated), `edit --clear-messaging-contact` | Reminders shows the reminder when you message that person in Messages. Give the person's phone numbers or email addresses, or their name or contact identifier as Contacts has it. A name must match one contact, uses all of that contact's phone numbers and emails, and needs Contacts access: run `remctl permissions contacts` once. Without it, a name fails with `contacts_access_required`; two or more matches fail with `contact_ambiguous` and their identifiers. Nothing is written in either case. Replaces an earlier messaging contact. `info --json` and `export --format json` report `messagingContact` as `{"phones": [...], "emails": [...]}`, or `null`. |
| Assignment | `--assign`, `--unassign` | Shared lists only. |
| Subtasks | `--subtask TITLE` or `--subtask '{json}'` | JSON accepts `title`, `notes`, `due`, `priority`, `alarm`, `recurrence`, `earlyReminder`, `url`/`urls`, `tags`, `image`/`images`, `flagged`, `urgent`, and location fields. Additive: new subtasks follow existing ones, in the order given. `subtaskPlacement` in the private result is `afterExisting`, `first` (the parent had none), `unconfirmed` (the existing order couldn't be read, so the batch went first), or `unordered` (this macOS can't order subtasks). To nest an existing reminder instead, use `reminder-move --parent`. |
| Images | `--image PATH` (repeatable) | Additive. Other file types are rejected because Reminders does not show them. |
| Flag, urgent | `--flagged`/`--no-flagged`, `--urgent`/`--no-urgent` | |
| Early Reminder | `--early-reminder 15m|1h|2d|1w|1mo|clear` | Needs a due date. |
| Location alarm | `--location-title`, `--latitude` and `--longitude` or `--location-address`, `--radius`, `--proximity` | Saved through EventKit. Replaces an existing location alarm. `--radius` is 1 to 100000 meters, 100 by default. |
| Groceries | `--grocery` | Only in a Groceries list. |

Images are additive: RemCTL adds them and does not remove or replace existing ones.

`--set-url`, `--clear-urls`, `--no-section`, `--messaging-contact`, `--clear-messaging-contact`, and the smart-list forms of `--new-section` and `section-create` need helper protocol 5. RemCTL refuses an older helper before writing anything.

### Location alarms from an address

`--location-address` turns a street address into coordinates with Apple's geocoder, inside the signed host, before anything is written. It works on `add` and `edit` with `--private`, like the rest of the location options, and cannot be combined with `--latitude`/`--longitude`. The lookup has a 10-second limit.

RemCTL uses the match only when all four hold: there is exactly one match; it covers less than about a kilometer; it names the street or place you typed; and your address also gives a town or postal code. Apple's geocoder can return one incorrect match: `Main Street 1` came back as a different street in England, and `Via Roma 1` as one of thousands of towns with that street. Otherwise the command stops and changes nothing:

| Code | Meaning |
| --- | --- |
| `location_not_found` | No match. Check the address, or pass coordinates. |
| `location_ambiguous` | Several matches. `candidates` lists them; pass a fuller address or one candidate's coordinates. |
| `location_imprecise` | One match that covers a whole city or region, such as `Rome`. Pass a street address, or its coordinates if the area is really meant. |
| `location_unconfirmed` | One match RemCTL cannot tie to what you typed. `reason` is `street_mismatch` (the match is a different street or place) or `no_town` (the address gives no town or postal code). `candidates` shows the guess. |
| `location_label_not_address` | A personal label such as `Home` or `Work`. RemCTL cannot know that address and will not guess it. Pass the address and use `--location-title Home`. |
| `location_lookup_timeout`, `location_lookup_failed`, `location_lookup_denied` | The geocoder did not answer, failed, or refused. |
| `invalid_location_radius`, `location_address_conflict` | Checked before the lookup. |

The location title defaults to the match's name. The result reports what was used under the location step's `resolvedLocation`: the query, title, address, coordinates, precision, radius, and proximity. `remctl location-lookup ADDRESS` runs the same lookup without writing, so a person or an agent can review the match first. Apple's geocoder resolves addresses better than business names: `1 Apple Park Way, Cupertino` resolves, while `Apple Park` may not.

If a private step fails after the reminder was created, `add --json` prints `{"status": "partial", "id": …, "numericId": …, "failed": "…", "error": "…"}`. The reminder exists. Finish it with `edit`; do not run `add` again.

## Import and export

```bash
remctl export --list Shopping --format json > shopping.json
remctl export --list-id 153 --format json > shopping.json
remctl export --format csv > all-reminders.csv
remctl import shopping.json --dry-run       # validate without creating anything
remctl import shopping.json
remctl import - --json < shopping.json
```

`import` reads a JSON array from a file, or from standard input with `-` (up to 8 MiB, not from a terminal). Supported fields: `title` (required), `list`, `notes`, `due` or `dueDate`, `priority`, `url`, `recurrence`, `alarm`, and boolean `flagged`. Other keys are ignored. It creates ordinary reminders through `add`; it does not restore completion state, tags, sections, subtasks, attachments, assignments, or private metadata. An export is therefore not a full backup.

`recurrence` accepts a CLI spec string or the structured object produced by JSON export. Structured rules preserve intervals, weekday positions, month/year filters, occurrence counts, and end dates. The same object works in `--subtask` JSON. Invalid or unknown recurrence fields are rejected.

The whole array is validated before the first write. `--dry-run` stops there and prints `{"status": "valid", "count": N, "created": 0}`. Invalid input creates nothing and exits 1; with `--json`, field errors come back as `{"status": "error", "code": "invalid_import", "errors": [...]}` on stderr. During the import, each success is reported on stderr as `imported index=N id=ID`. The final line on stdout is one JSON object with `status` (`completed` or `partial`), `created`, `createdIds`, `errors`, and `total`. A partial import exits 1 and keeps what was created; retry only the failed indexes.

## Links

```bash
remctl link 23880              # x-apple-reminderkit deep link
remctl link -l Shopping        # every active reminder in a list
remctl link --list-id 153
remctl open 23880              # open the reminder in Reminders
remctl open                    # open the app
```

## Inline images

```bash
remctl info 847 --images
remctl show Work --images --verbose
remctl today --images --verbose --image-mode halfblock --image-width 48
```

`--images` draws image attachments in the terminal. `info` draws them whenever `--images` is passed; list commands draw them only with `--verbose`. Drawing happens only on a real terminal, never in pipes, `--json`, or table output.

| Flag | Environment | Default |
| --- | --- | --- |
| `--images` | `REMCTL_IMAGES=1` | off |
| `--image-mode kitty|iterm2|halfblock|none` | `REMCTL_IMAGE_MODE` | detected from the terminal |
| `--image-width N` | `REMCTL_IMAGE_WIDTH` | about 40% of the terminal width, 24 to 100 cells |

Detection: Kitty graphics on Ghostty, Kitty, WezTerm, and Konsole; iTerm2's protocol on iTerm2 and Blink; half-block characters on other truecolor terminals. Terminals with no usable protocol skip the image and keep the filename line. Decoding uses Pillow when installed, otherwise macOS `sips`. Files over 16 MB are listed but not drawn. `(file not downloaded on this Mac)` and `(preview unavailable)` explain a missing render. `REMCTL_IMAGES_FORCE=1` skips the terminal check and exists for tests only.

## Multiple accounts

RemCTL supports multiple Reminders accounts — iCloud, Exchange, and on-device local — simultaneously. Each account is stored in a separate database file. By default, RemCTL reads from and writes to the account with the most reminders; all existing behavior is unchanged when only one account is active.

### Discovering accounts

```bash
remctl accounts          # list all connected accounts with their type and default status
remctl accounts --json   # machine-readable output
```

### Reading across accounts

Pass `--all-accounts` to any read command to include all connected accounts (`export` and `import` are the exception — see below). Pass `--account NAME` to restrict the scope to a single named account.

```bash
remctl lists --all-accounts
remctl today --all-accounts
remctl flagged --all-accounts
remctl search "meeting" --all-accounts
remctl tags --all-accounts
remctl sections --all-accounts
remctl stats --all-accounts
remctl show --list-id 1 --account Exchange
remctl show Tasks --account Exchange
```

When multiple accounts are active, human output groups results under a bold account name header. JSON output includes `account` and `accountType` fields on each item. The table format adds an Account column. `tags` returns the deduplicated union across accounts; `stats --all-accounts` prints a per-account breakdown followed by a combined total.

`export` and `import` are the exception: they operate on a single account. Both accept `--account NAME`, but not `--all-accounts`. Because reminder IDs are unique only within an account, an all-account dump would carry colliding IDs; to avoid a backup that silently spans accounts, `export` refuses any `all`-scope (whether from `accountScope` or the environment) and exits with an error directing you to pass `--account NAME`. Export each account separately to back up everything.

### Writing to a specific account

Pass `--account NAME` to any write command to target a reminder or list in a specific account.

```bash
remctl add "Send invoice" -l Work --account Exchange
remctl done 23 --account Exchange
remctl edit 23 --title "Updated title" --account Exchange
remctl delete 23 --force --account Exchange
remctl flag 23 --account iCloud
```

Reminder IDs (`Z_PK`) are unique only within a single account. When the active scope spans more than one account — because `--all-accounts` is in effect or `accountScope` is set to `all` — RemCTL resolves a bare `done 23` / `edit 23` / `info 23` by searching every active account: a unique match is acted on automatically, while an ID or list name present in multiple accounts produces a disambiguation error listing the candidates and requires `--account`. In the default single-account scope, IDs resolve against that account exactly as before.

> **Note on non-iCloud accounts.** Exchange and other CalDAV accounts do not store the CloudKit identifier that iCloud reminders carry. RemCTL resolves a stable EventKit identifier for these reminders through the bridge so that create, edit, complete, and delete work normally and sync to the server. Two features are iCloud/on-device only and are unavailable for Exchange/CalDAV reminders: **flagging** (`flag`, `unflag`, and `add --flag` fail with `code: "flag_unsupported_for_account"` — those accounts have no flag attribute; use priority instead) and **deep links** (`link` reports no link, and `open` falls back to launching Reminders.app). To Do "Important (starred)" tasks come through as priority, not flags — see [Flags](#flags).
>
> **Exchange sync is not instant.** Unlike iCloud (which pushes through CloudKit immediately), Exchange/CalDAV changes are uploaded by macOS on a short sync cycle, so a `done`/`add`/`edit`/`delete` may take a minute or two to appear on the server. The change applies locally right away; if you check the server immediately and don't see it yet, give the sync cycle time rather than re-issuing the command.

### Setting a default account scope

The default scope (single account) can be overridden persistently via the config file or an environment variable:

```bash
remctl config accountScope all      # show all accounts by default for every command
remctl config accountScope Exchange # restrict all commands to Exchange by default
remctl config accountScope          # show the current setting
```

```bash
REMCTL_ACCOUNT_SCOPE=all remctl today    # one-shot override via environment variable
```

### Configuration

```bash
remctl config                        # show all current settings
remctl config --help                 # list every supported key and its meaning
remctl config accountScope           # get a single setting
remctl config accountScope all       # set a setting
remctl config accountScope ""        # clear a setting (restore the default)
```

The configuration file is stored at `~/.config/remctl/config.json` and can be edited directly. Three keys are recognized:

| Key | Purpose | Equivalent environment variable |
|-----|---------|----------------------------------|
| `accountScope` | Default account scope: `all`, an account name, or `""` for the auto-detected default | `REMCTL_ACCOUNT_SCOPE` |
| `storeDir` | Override the Reminders Stores directory | `REMCTL_STORE_DIR` |
| `dbPath` | Pin a specific database file (full path); bypasses auto-detection | `REMCTL_DB` |

Setting a key to an empty string removes it. Environment variables always take precedence over the config file. `dbPath` pins one exact `.sqlite` file and overrides `storeDir`; use `storeDir` to point auto-detection at a non-standard Stores directory while still selecting among the accounts it contains.

```bash
remctl config storeDir "/Volumes/Backup/Reminders/Stores"   # non-standard location
remctl config dbPath "/path/to/Data-XXXX.sqlite"            # pin one exact database
```

Custom stores (`storeDir`, `dbPath`, `REMCTL_DB`) run only in direct mode, like `REMCTL_STORE_DIR`: commands bypass the Capability Host and need the caller's own Full Disk Access, and `REMCTL_CAPABILITY_HOST=force` with a custom store is an error. `config` runs locally and is not available through the MCP `run` tool.

### Flag placement

Account flags may be given either before or after the command, so both forms are equivalent:

```bash
remctl --account Exchange today
remctl today --account Exchange
remctl --all-accounts lists
remctl lists --all-accounts
```

## Setup commands

```bash
remctl onboard                         # guided setup; repeat any time
remctl onboard --json                  # checks only, no questions
remctl doctor                          # health report
remctl doctor --for-agent --json       # readiness for scripts and agents
remctl permissions full-disk-access    # reopen the Full Disk Access helper
remctl permissions contacts            # optional: allow --messaging-contact to take a name
remctl setup --shell auto              # shell completion
remctl completion zsh
remctl mcp install                     # connect AI apps
remctl mcp status
REMCTL_CAPABILITY_HOST=force remctl stats --json    # prove the host route works
REMCTL_CAPABILITY_HOST=direct remctl stats --json   # bypass the host (diagnostics only)
```

`onboard` is described in [installation.md](installation.md#onboarding). `doctor --for-agent --json` reports `access.direct` and `access.effective`; `access.effective.ready` plus `capabilityHost.fullReady` is the readiness gate. When the host is ready, the `store_dir` and `database` checks are ok even for a caller without Full Disk Access; that caller's own result is in each check's `direct` field and in `access.direct`. `capabilityHost.privateProtocol.compatible` reports whether the sealed private helper matches the CLI; if not, reinstall the same way you installed (`./install.sh --from-source`, or the latest release). `doctor` also warns when the zsh completion directory is not on `fpath`.

The `mcp` commands are documented in [mcp.md](mcp.md). `workspace` is an internal command the [Codex plugin](desktop-plugin.md) uses to read snapshots; you don't need to run it.

## Environment variables

| Variable | Effect |
| --- | --- |
| `REMCTL_CAPABILITY_HOST=auto|force|direct` | `auto` (default) uses the host when installed; `force` requires it; `direct` bypasses it and needs the caller's own permissions |
| `REMCTL_STORE_DIR` | Custom Reminders store; implies `direct`; conflicts with `force` |
| `REMCTL_BRIDGE_PATH`, `REMCTL_PRIVATE_PATH`, `REMCTL_PERMISSIONS_PATH` | Helper overrides for `direct` mode only; the host uses its sealed helpers |
| `REMCTL_CONFIG_DIR` | Config directory (default `~/.config/remctl`) |
| `REMCTL_ACCOUNT_SCOPE` | Default account scope (`all` or an account name); needs the multi-account extension |
| `REMCTL_DB` | Pin one Reminders store file; needs the multi-account extension (config key `dbPath`) |
| `REMCTL_SKIP_ONBOARD=1` | Never run onboarding automatically |
| `REMCTL_IMAGES`, `REMCTL_IMAGE_MODE`, `REMCTL_IMAGE_WIDTH` | Inline image defaults; flags win |
| `REMCTL_MCP_DEBUG=1` | Per-request trace from the MCP server on stderr |
| `NO_COLOR=1` | Plain output |
