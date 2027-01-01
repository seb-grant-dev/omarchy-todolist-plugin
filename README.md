# Todo + Calendar (Omarchy plugin)

Persistent todo list and calendar, docked, floating, or hidden on a chosen
monitor. See `docs/superpowers/specs/2026-09-09-omarchy-todo-calendar-plugin-design.md`
for the full design.

## Install

    ln -s "$(pwd)/plugin" ~/.config/omarchy/plugins/sebastiangrant.dashboard
    cp plugin/config.example.json plugin/config.json

Edit `plugin/config.json`:

- `monitor`: exact output name from `hyprctl monitors -j` (the `name` field).
- `mode`: `"docked"` (reserves screen space), `"floating"` (overlay), or
  `"hidden"` (panel is not shown).
- `width`: panel width in pixels (the panel always spans the full height of
  the target monitor; only the width is configurable).
- `dataDir`: where todo JSON files live — point this at a Git/iCloud/Drive
  synced folder to share your list across machines, or use `gitSync` below.
- `icsFiles`: array of local `.ics` file paths to show as calendar events
  (non-recurring events only — no RRULE expansion).
- `dateFormat`: how dates are typed and shown, e.g. `"dd/MM/yyyy"`. Use `d`,
  `M` (capital) and `y` only. Leave it empty to follow the system's short date
  format (`LC_TIME`).
- `gitSync`: `true` to periodically commit and push `dataDir` if it's
  already a git repo (see "Git sync" below). Default `false`.
- `gitSyncIntervalMinutes`: how often to run the sync, in minutes. Default
  `15`.

Enable it in `~/.config/omarchy/shell.json`:

```json
"plugins": [{ "id": "sebastiangrant.dashboard" }]
```

Then `omarchy restart shell`.

## Cycling docked/floating/hidden live

    omarchy-shell sebastiangrant.dashboard toggleMode

Each call advances to the next mode in order: docked → floating → hidden →
docked → ...

Bind this to a key in `~/.config/hypr/bindings.lua` for one-key cycling.
This repo binds it to `SUPER + T`. **Note:** `SUPER + T` is Omarchy's stock
binding for "toggle window floating/tiling"; binding it here replaces that
default, so the deployed system unbinds the stock action first. The actual
snippet added to `~/.config/hypr/bindings.lua`:

```lua
-- Dashboard plugin
-- Unbind existing SUPER+T (was: toggle window floating/tiling)
hl.unbind("SUPER + T")
o.bind("SUPER + T","Cycle dashboard docked/floating/hidden","omarchy-shell sebastiangrant.dashboard toggleMode")
```

## Tasks and projects

- Click a task's text to edit it. Enter saves, Esc cancels.
- A project is just a name saved on the task. Type a new one to create it, or
  pick a suggestion. Projects no task uses any more drop off the list.
- Use "Group by" to sort the list by due date or by project. The choice is kept
  in `~/.local/state/sebastiangrant.dashboard/`, so it isn't synced.
- Calendar counts use each task's own due date, so overdue tasks count on the
  day they were due, not today.

## Data layout

    <dataDir>/today.json       # due today or overdue
    <dataDir>/thisweek.json    # due later this ISO week
    <dataDir>/thismonth.json   # due later this month
    <dataDir>/someday.json     # no due date, or due beyond this month
    <dataDir>/archive/YYYY-MM.json   # completed tasks, by completion month

## Git sync

Set `gitSync: true` (and optionally `gitSyncIntervalMinutes`) to have the
plugin periodically commit and push `dataDir` on its own. Every interval,
it:

1. Does nothing if `dataDir` isn't a git repo.
2. Fetches from `origin`, if there is one.
3. Commits any local changes (`Auto-sync: <timestamp>`), rebases them onto what
   was fetched, and reloads the lists. Edits you make during this brief step are
   applied once it's done.
4. Pushes. With no `origin` it only commits locally, and if the fetch failed
   (say, offline) it leaves pushing to the next cycle.

A rebase conflict aborts the rebase and retries next cycle. There's no automatic
conflict resolution, so a real conflict needs fixing by hand in `dataDir`.

The plugin never runs `git init`, `git remote add`, or sets up
credentials — create the repo, add its remote, and make sure
non-interactive push (SSH key / credential helper) already works from a
plain terminal before enabling this.

## Behavioral notes

- The panel uses `WlrKeyboardFocus.OnDemand`, so clicking a checkbox,
  calendar day, or text field can steal keyboard focus away from whatever
  window you were previously typing in. Focus returns to normal once you
  click back into another window.
- The panel uses `WlrLayer.Top`, so in floating mode it paints over
  fullscreen windows (video players, games, etc.) with no auto-hide —
  there's no way to make it temporarily get out of the way short of
  toggling to a different monitor or removing the plugin.

## Tests

All of these use throwaway data:

    node plugin/scripts/test-util.js          # dates, buckets, projects, counts
    node plugin/scripts/test-ics-parser.js    # minimal .ics VEVENT parser
    bash plugin/scripts/test-git-sync.sh      # git steps (needs git)
    bash plugin/scripts/test-store.sh         # storage and sync (needs Quickshell)

## Known limitations

- Git sync (`gitSync`) is opt-in and only commits/pushes an already-set-up
  repo — it never creates the repo, adds a remote, or handles auth. For
  non-git cloud sync (iCloud, Drive, etc.), point `dataDir` at an
  already-synced folder instead.
- No calendar event creation — `.ics` files are read-only.
- No recurring-event expansion — only non-recurring events show.
- No file locking — last write wins if you edit files externally while
  the shell is also writing.
- Renaming a project means editing each of its tasks.
- **Changes made outside the plugin aren't noticed while the shell is
  running**, except those the plugin's own git sync pulls in. That includes
  hand edits, other sync tools (iCloud, Drive), running `git pull` yourself,
  `.ics` files and `config.json`. The next edit to the same list in the panel
  **overwrites an outside change** to it. Run `omarchy restart shell` after
  changing files from elsewhere, before using the panel again.
