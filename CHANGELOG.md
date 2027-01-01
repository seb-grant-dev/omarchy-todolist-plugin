# Changelog

Notable changes to this plugin. Versions follow [Semantic Versioning](https://semver.org).

## 1.1.0 - 2027-01-01

### Added

- Projects: give a task a project when adding or editing it. The field suggests
  projects you already use.
- Group the list by due date or by project. Your choice is remembered on each
  machine.
- Edit a task by clicking its text: change the wording, project or due date.
- The calendar shows how many open tasks are due each day, and selecting a day
  lists them.
- `dateFormat` setting, for when you want a different format from the system's.
- Recently completed tasks, with one-click undo.
- Optional git sync of the data folder (`gitSync`, `gitSyncIntervalMinutes`).
- The dashboard keybind cycles through docked, floating and hidden.

### Changed

- Due dates are shown in the same format you type them, instead of always
  `YYYY-MM-DD`. Typed dates can skip leading zeros and use a 2-digit year.
- An invalid due date now shows a message instead of silently doing nothing.
- Headings and task details are easier to read on themes with a faint muted
  colour.

### Fixed

- Git sync no longer loses tasks that arrive from another machine. They used to
  be overwritten by the next local edit.
- Changes pulled by git sync appear without restarting the shell.
- Recently completed tasks no longer disappear on the 1st of each month.
- The first git sync to an empty remote now works.
- The panel shows again after an Omarchy update.

## 1.0.0

Initial version: todo list sorted by due date, monthly archive of completed
tasks, and a calendar with events from local `.ics` files.
