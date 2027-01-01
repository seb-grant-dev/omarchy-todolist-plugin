import QtQuick
import Quickshell
import Quickshell.Io

// Remembers how the list is grouped across restarts. Kept in the local state
// directory rather than dataDir, so each machine has its own choice.
QtObject {
  id: root

  property string groupBy: "due" // or "project"

  readonly property string _dir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
    + "/sebastiangrant.dashboard"

  function setGroupBy(value) {
    if (value === root.groupBy) return
    root.groupBy = value
    save.running = false
    save.command = ["sh", "-c", "mkdir -p \"$1\" && printf '%s\\n' \"$2\" > \"$1/group-by\"", "sh", root._dir, value]
    save.running = true
  }

  property Process save: Process { id: save }

  property FileView file: FileView {
    path: root._dir + "/group-by"
    printErrors: false
    onLoaded: if (text().trim() === "project") root.groupBy = "project"
  }
}
