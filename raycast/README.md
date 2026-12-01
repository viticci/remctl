# RemCTL for Raycast

Apple Reminders in Raycast, with everything RemCTL can do: sections, synced tags, subtasks, smart lists, templates, urgent reminders, and an AI that can use all of it.

It needs RemCTL 2.7 or later, installed and set up (`remctl doctor` says ready). The extension never touches Reminders itself: every read and write goes through the `remctl` command and its signed Capability Host.

## Try it

```bash
cd raycast
npm install
npm run dev
```

`npm run dev` adds the extension to Raycast in development mode and reloads it when a file changes.

## Commands

| Command | What it does |
| --- | --- |
| Today, Upcoming, Flagged | Reminders by date or state. The search bar's dropdown switches to any view, list, or smart list. |
| Search Reminders | Every reminder, filtered as you type by title, notes, list, section, tags, and links. |
| My Lists | Lists with their real Reminders badges and counts, groups, and smart lists. Create, edit, pin, export, save as template, manage sections. |
| Add Reminder | A form with every field RemCTL supports. Keeps a draft if you leave. |
| Quick Add Reminder | From root search: `Call Anna #home !! @Family` with a due date argument such as `tomorrow 9:00`. |
| Reminders Menu Bar | Today's count in the menu bar. Click a reminder to complete it, ⌥-click to open it. |
| Recently Deleted, Reminder Templates, RemCTL Status | Recovery, templates, and a health report. |
| Remind Me About This Tab, Add Selected Text as Reminder | Capture from the browser or any app. |

In any reminder list: ↵ completes, ⌘E edits, ⌘I shows details, ⌘⇧D schedules, ⌘⇧P sets priority, ⌘⇧F flags, ⌘⇧M moves to a list, ⌘⌥↑/↓ reorder, ⌘⌥→/← indent and outdent, ⌃X deletes.

## AI

Type `@remctl` in AI Chat, or open Ask RemCTL. The AI has one tool for each RemCTL capability (27 in all), follows the instructions in `ai.yaml`, and asks before every change; Raycast's Always Allow skips the question for a tool you trust. `@` in the chat composer can also attach a reminder or a list. `npx ray evals` runs the evals in `ai.yaml`, which also appear as suggested prompts.

## How it works

- Reads use `remctl workspace`, which returns every active reminder, list, section, and smart list in one call (about 0.4 s). The result is cached and shared by every command, so each one draws from the cache at once and refreshes in the background.
- Writes run `remctl` with exact arguments. The visible rows change before RemCTL finishes and roll back if it fails.
- Raycast's PATH has macOS's Python 3.9, so the extension runs `remctl` with the Python that RemCTL's installer recorded. Preferences can override both paths.

[PLAN.md](PLAN.md) maps every RemCTL command to its place in Raycast.
