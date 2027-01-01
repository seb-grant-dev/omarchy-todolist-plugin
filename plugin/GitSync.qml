import QtQuick
import Quickshell.Io

// Periodically commits and pushes dataDir if it's a git repo. Opt-in via
// config's `gitSync: true` — the plugin never runs `git init`, `git remote
// add`, or handles auth/SSH-agent/credential prompts; the repo and its
// remote must already be set up by hand (see README's "Git sync" section).
//
// Each cycle is fetch -> integrate -> push (see scripts/git-sync.sh). The
// store holds edits during integrate, the only step that changes its files,
// and re-reads them afterwards.
QtObject {
  id: root

  property var store: null
  property bool enabled: false
  property int intervalMinutes: 15

  readonly property string dataDir: store ? store.dataDir : ""
  readonly property bool active: enabled && !!store && store.loaded
  readonly property string scriptPath:
    decodeURIComponent(String(Qt.resolvedUrl("scripts/git-sync.sh")).replace(/^file:\/\//, ""))

  property bool _canPush: false
  // Don't warn every cycle about a setup that simply has no repo or remote.
  property bool _warnedNotRepo: false
  property bool _warnedNoRemote: false

  // Also runs once at startup, as soon as the store has read its files.
  readonly property bool _startNow: active && store.ready
  property bool _started: false
  on_StartNowChanged: {
    if (!root._startNow || root._started) return
    root._started = true
    Qt.callLater(root.sync)
  }

  signal finished()

  function sync() {
    if (!root.active) return
    if (fetchProc.running || integrateProc.running || pushProc.running) return
    fetchProc.running = true
  }

  function _warnFailed(step, exitCode) {
    console.warn("sebastiangrant.dashboard: git sync failed to " + step + " (exit code " + exitCode
      + ") for dataDir=" + root.dataDir + " — will retry next cycle")
  }

  property Timer timer: Timer {
    // Minimum 1 minute so a stray 0/negative config value can't spin the
    // sync loop continuously.
    interval: Math.max(1, root.intervalMinutes) * 60 * 1000
    running: root.active
    repeat: true
    onTriggered: root.sync()
  }

  property Process fetchProc: Process {
    id: fetchProc
    command: ["bash", root.scriptPath, "fetch", root.dataDir]
    onExited: (exitCode, exitStatus) => {
      if (exitCode === 3) {
        if (!root._warnedNotRepo) {
          root._warnedNotRepo = true
          console.warn("sebastiangrant.dashboard: gitSync is enabled but dataDir="
            + root.dataDir + " is not a git repo — disable gitSync or `git init` it yourself")
        }
        root.finished()
        return
      }
      if (exitCode === 2) {
        if (!root._warnedNoRemote) {
          root._warnedNoRemote = true
          console.warn("sebastiangrant.dashboard: dataDir=" + root.dataDir
            + " has no 'origin' remote — committing locally only, never pushing")
        }
      } else if (exitCode !== 0) {
        root._warnFailed("fetch", exitCode)
      }
      // Without a remote, or offline, local changes are still committed.
      root._canPush = exitCode === 0
      if (root.store.holdEdits()) integrateProc.running = true
      else root.finished()
    }
  }

  property Process integrateProc: Process {
    id: integrateProc
    command: ["bash", root.scriptPath, "integrate", root.dataDir]
    onExited: (exitCode, exitStatus) => {
      root.store.reloadAndRelease()
      if (exitCode !== 0) root._warnFailed("merge changes", exitCode)
      if (exitCode === 0 && root._canPush) pushProc.running = true
      else root.finished()
    }
  }

  property Process pushProc: Process {
    id: pushProc
    command: ["bash", root.scriptPath, "push", root.dataDir]
    onExited: (exitCode, exitStatus) => {
      if (exitCode !== 0) root._warnFailed("push", exitCode)
      root.finished()
    }
  }
}
