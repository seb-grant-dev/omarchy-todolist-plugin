import QtQuick
import Quickshell
import Quickshell.Io
import "Util.js" as Util

// Run by ../test-store.sh, which copies this next to the plugin's QML and
// prepares DATA (a git clone) and OTHER (a second clone of the same remote).
ShellRoot {
  id: root
  property int fails: 0
  property string now: new Date().toISOString()
  property string today: Util.toISODate(new Date())

  function is(name, got, want) {
    var g = JSON.stringify(got), w = JSON.stringify(want)
    if (g === w) { console.log("ok   " + name); return }
    root.fails++
    console.log("FAIL " + name + ": expected " + w + ", got " + g)
  }
  function texts(list) { return list.map(function(t) { return t.text }).sort() }
  function id(text) { return store.openTasks.find(function(t) { return t.text === text }).id }

  property var steps: [
    function() {
      is("recently completed spans months", texts(store.recentCompletedTasks), ["done last month", "done this month"])
      store.uncompleteTask("prev1")
      is("undo from last month", texts(store.openTasks), ["done last month", "existing"])
      store.addTask("  new  ", root.today, "TODO plugin")
      store.updateTask("t1", { text: "existing edited", dueDate: root.today, project: "Gobby Llamas" })
      is("project reuses spelling", store.openTasks.find(function(t) { return t.text === "new" }).project, "Todo plugin")
      is("edit moves bucket", texts(store.todayTasks), ["existing edited", "new"])
      store.updateTask("t1", { text: "  ", dueDate: null, project: null })
      is("empty text isn't saved", texts(store.todayTasks), ["existing edited", "new"])
      sync.sync()
    },
    function() {
      is("first sync keeps everything", texts(store.openTasks), ["done last month", "existing edited", "new"])
      other.running = true // the other machine adds a task and pushes it
    },
    function() {
      sync.sync()
      holdWatch.running = true // edits as soon as the store is holding
    },
    function() {
      is("edit was made mid-sync", root.editedWhileHeld, true)
      is("pulled task and mid-sync edit both kept", texts(store.openTasks),
        ["done last month", "existing edited", "from other machine", "mid-sync"])
      breakFile.running = true
    },
    function() {
      is("hold", store.holdEdits(), true)
      store.reloadAndRelease()
      settle.running = true
    },
    function() {
      is("unparsable file keeps memory copy", texts(store.todayTasks), ["existing edited", "mid-sync"])
      check.running = true
    }
  ]
  property int step: 0
  property bool editedWhileHeld: false
  function next() {
    if (step >= steps.length) return
    var fn = steps[step++]
    fn()
  }

  TodoStore {
    id: store
    dataDir: Quickshell.env("DATA")
    onReadyChanged: if (ready && root.step === 0) Qt.callLater(root.next)
  }
  GitSync { id: sync; store: store; enabled: root.step > 0; _started: true; onFinished: Qt.callLater(root.next) }

  Timer {
    id: holdWatch; interval: 1; repeat: true
    onTriggered: if (store._held) {
      running = false
      root.editedWhileHeld = true
      store.addTask("mid-sync", root.today, null)
      store.removeTask(root.id("new"))
    }
  }
  Timer { id: settle; interval: 300; onTriggered: root.next() }
  Process { id: other; command: ["bash", Quickshell.env("HELPER"), "other"]; onExited: root.next() }
  Process { id: breakFile; command: ["bash", Quickshell.env("HELPER"), "break"]; onExited: root.next() }
  Process {
    id: check
    command: ["bash", Quickshell.env("HELPER"), "check"]
    stdout: StdioCollector { onStreamFinished: {
      root.is("files on disk", text.trim(), "archive-prev:0 someday-other:1 today-broken:1")
      console.log(root.fails === 0 ? "test-store: passed" : "test-store: FAILED")
      Qt.quit()
    } }
  }
  Timer { interval: 20000; running: true; onTriggered: { console.log("test-store: FAILED (timed out at step " + root.step + ")"); Qt.quit() } }
}
