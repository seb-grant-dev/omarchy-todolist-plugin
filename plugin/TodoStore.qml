import QtQuick
import Quickshell
import Quickshell.Io
import "Util.js" as Util

QtObject {
  id: root

  property string dataDir: ""
  property var todayTasks: []
  property var thisWeekTasks: []
  property var thisMonthTasks: []
  property var somedayTasks: []
  property var recentCompletedTasks: []
  property bool loaded: false

  readonly property int recentCompletedWindowDays: 7

  readonly property var openTasks: todayTasks.concat(thisWeekTasks, thisMonthTasks, somedayTasks)
  readonly property var projects: Util.projectNames(openTasks.concat(recentCompletedTasks))

  // True once everything on disk has been read, so a sync can safely start.
  readonly property bool ready: loaded && _archivesPending === 0

  property int _pendingBucketLoads: 4
  property var _parseFailedBuckets: ({})

  // Two months of archive are kept so "recently completed" still covers a full
  // week just after the 1st.
  property string _archiveMonthKey: ""
  property var _archiveCache: []
  property var _previousArchiveCache: []
  property int _archivesPending: 2

  // Edits made while git is rewriting dataDir, or while files are being read,
  // wait here and are applied to the fresh lists afterwards. Applying them to
  // the old lists would write those over whatever just arrived.
  property bool _held: false
  property int _reloadPending: 0
  property var _queue: []

  signal tasksChanged()

  readonly property string todayPath: dataDir + "/today.json"
  readonly property string weekPath: dataDir + "/thisweek.json"
  readonly property string monthPath: dataDir + "/thismonth.json"
  readonly property string somedayPath: dataDir + "/someday.json"
  readonly property string archiveDir: dataDir + "/archive"

  // Returns null when the text isn't valid JSON, so callers can tell a broken
  // file (mid-write, or hand-edited) from an empty one.
  function parseList(raw) {
    if (!raw || raw.trim() === "") return []
    try {
      var parsed = JSON.parse(raw)
      return Array.isArray(parsed) ? parsed : []
    } catch (e) {
      console.warn("sebastiangrant.dashboard: failed to parse todo file:", e)
      return null
    }
  }

  function newTaskId() {
    return "t_" + Date.now() + "_" + Math.floor(Math.random() * 10000)
  }

  function archivePathForKey(key) {
    return root.archiveDir + "/" + key + ".json"
  }

  // ---------------------------------------------------------- public API

  function addTask(text, dueDate, project) {
    var clean = String(text || "").trim()
    if (!clean) return
    _edit(function() {
      rolloverAndWrite(root.openTasks.concat([{
        id: newTaskId(),
        text: clean,
        dueDate: dueDate || null,
        project: Util.cleanProject(project, root.projects),
        notes: "",
        createdAt: new Date().toISOString(),
        completedAt: null
      }]))
    })
  }

  // values: {text, dueDate, project}
  function updateTask(taskId, values) {
    var clean = String(values.text || "").trim()
    if (!clean) return
    _edit(function() {
      // The task's own old project is excluded, so a project's capitalisation
      // can be corrected when this is its only task.
      var others = root.openTasks.filter(function(t) { return t.id !== taskId })
      var names = Util.projectNames(others.concat(root.recentCompletedTasks))
      rolloverAndWrite(root.openTasks.map(function(t) {
        if (t.id !== taskId) return t
        return Object.assign({}, t, {
          text: clean,
          dueDate: values.dueDate || null,
          project: Util.cleanProject(values.project, names)
        })
      }))
    })
  }

  function removeTask(taskId) {
    _edit(function() {
      rolloverAndWrite(root.openTasks.filter(function(t) { return t.id !== taskId }))
    })
  }

  function completeTask(taskId) {
    _edit(function() {
      var task = root.openTasks.find(function(t) { return t.id === taskId })
      if (!task) return
      var done = Object.assign({}, task, { completedAt: new Date().toISOString() })
      root._archiveCache = root._archiveCache.concat([done])
      _write(archiveFile, root._archiveCache)
      rolloverAndWrite(root.openTasks.filter(function(t) { return t.id !== taskId }))
    })
  }

  // Reverses completeTask(). The task may be in either loaded month.
  function uncompleteTask(taskId) {
    _edit(function() {
      var matches = function(t) { return t.id === taskId }
      var others = function(t) { return t.id !== taskId }
      var task = root._archiveCache.find(matches)
      if (task) {
        root._archiveCache = root._archiveCache.filter(others)
        _write(archiveFile, root._archiveCache)
      } else {
        task = root._previousArchiveCache.find(matches)
        if (!task) return
        root._previousArchiveCache = root._previousArchiveCache.filter(others)
        _write(previousArchiveFile, root._previousArchiveCache)
      }
      rolloverAndWrite(root.openTasks.concat([Object.assign({}, task, { completedAt: null })]))
    })
  }

  // Called after midnight: re-sorts tasks into buckets and, on the 1st, moves
  // on to the new month's archive.
  function dayChanged() {
    _edit(function() { rolloverAndWrite(root.openTasks) })
  }

  // Starts holding edits and finishes outstanding writes, so files on disk
  // match memory and stay put until reloadAndRelease(). Returns false (and
  // holds nothing) if the store isn't ready.
  function holdEdits() {
    if (!root.ready || root._held) return false
    root._held = true
    _allFiles().forEach(function(f) { f.waitForJob() })
    return true
  }

  // Re-reads every file, then applies the edits made in the meantime.
  function reloadAndRelease() {
    if (!root._held || root._reloadPending > 0) return
    var files = _allFiles()
    root._parseFailedBuckets = {}
    root._reloadPending = files.length
    files.forEach(function(f) { f.reload() })
  }

  // --------------------------------------------------------------- internals

  function _allFiles() {
    return [todayFile, weekFile, monthFile, somedayFile, archiveFile, previousArchiveFile]
  }

  function _edit(fn) {
    if (!root.loaded) return
    root._queue.push(fn)
    _drain()
  }

  function _drain() {
    while (root._queue.length > 0 && root.ready && !root._held) {
      // May start a read if the month has changed; that read drains the rest.
      _loadArchivesForToday()
      if (!root.ready) return
      root._queue.shift()()
    }
  }

  // Skips files whose content wouldn't change, so an edit in one bucket
  // doesn't rewrite the other three.
  function _write(file, list) {
    var text = JSON.stringify(list, null, 2) + "\n"
    if (file.text() !== text) file.setText(text)
  }

  // skipBuckets maps bucket names to true for files that must not be
  // rewritten: ones that just failed to parse, which would otherwise be
  // replaced before the user has had a chance to fix them.
  function rolloverAndWrite(tasks, skipBuckets) {
    var buckets = { today: [], thisweek: [], thismonth: [], someday: [] }
    var now = new Date()
    for (var i = 0; i < tasks.length; i++) {
      buckets[Util.bucketFor(tasks[i].dueDate, now)].push(tasks[i])
    }
    root.todayTasks = buckets.today
    root.thisWeekTasks = buckets.thisweek
    root.thisMonthTasks = buckets.thismonth
    root.somedayTasks = buckets.someday
    var skip = skipBuckets || {}
    if (!skip.today) _write(todayFile, buckets.today)
    if (!skip.thisweek) _write(weekFile, buckets.thisweek)
    if (!skip.thismonth) _write(monthFile, buckets.thismonth)
    if (!skip.someday) _write(somedayFile, buckets.someday)
    root._recomputeRecentCompleted()
    root.tasksChanged()
  }

  function _recomputeRecentCompleted() {
    root.recentCompletedTasks = Util.recentCompleted(
      root._previousArchiveCache.concat(root._archiveCache), new Date(), root.recentCompletedWindowDays)
  }

  function _loadArchivesForToday() {
    var key = Util.monthKey(new Date())
    if (key === root._archiveMonthKey) return
    archiveFile.waitForJob()
    previousArchiveFile.waitForJob()
    root._archiveMonthKey = key
    root._archivesPending = 2
    // Setting the path starts the read; an explicit reload() would read twice.
    archiveFile.path = archivePathForKey(key)
    previousArchiveFile.path = archivePathForKey(Util.previousMonthKey(key))
  }

  // Every FileView reports here exactly once per read. `list` is null when the
  // file couldn't be read or parsed.
  function _fileRead(name, list, missing) {
    var reloading = root._reloadPending > 0
    var value = list !== null ? list : (missing ? [] : null)
    if (value === null) {
      if (name !== "archive" && name !== "previousArchive") root._parseFailedBuckets[name] = true
      // On a reload the copy in memory is better than nothing.
      if (!reloading) value = []
    }
    if (value !== null) {
      if (name === "today") root.todayTasks = value
      else if (name === "thisweek") root.thisWeekTasks = value
      else if (name === "thismonth") root.thisMonthTasks = value
      else if (name === "someday") root.somedayTasks = value
      else if (name === "archive") root._archiveCache = value
      else root._previousArchiveCache = value
    }

    if (reloading) {
      root._reloadPending -= 1
      if (root._reloadPending > 0) return
      rolloverAndWrite(root.openTasks, root._parseFailedBuckets)
      root._held = false
      _drain()
    } else if (name === "archive" || name === "previousArchive") {
      root._archivesPending -= 1
      if (root._archivesPending > 0) return
      _recomputeRecentCompleted()
      _drain()
    } else {
      root._pendingBucketLoads -= 1
      _maybeFinishLoading()
    }
  }

  // Two independent gates must both clear before the store is allowed to
  // write anything: all four bucket files must have reported a load
  // result (success or failure — either way we know their real content,
  // since each bucket FileView's `path` only ever points at a real,
  // resolved dataDir-relative path — see below), AND `mkdir -p` must have
  // finished, so a write can't land in a not-yet-created directory. Each
  // bucket FileView's `path` is `root.dataDir ? root.<x>Path : ""` — a
  // live binding that only resolves to a real path once dataDir is
  // actually set, and is "" (which FileView treats as "nothing to load",
  // firing neither onLoaded nor onLoadFailed — verified empirically, see
  // final-fix-report) before that. This closes the startup race where the
  // degenerate `dataDir === ""` paths (e.g. "/today.json") used to load-fail
  // immediately and satisfy this gate long before the real dataDir/paths
  // were ever set, leaving only _dirsReady to guard the first write against
  // racing the real bucket loads. There is deliberately no explicit
  // `.reload()` call here for the bucket files — the path binding itself
  // triggers the load automatically the moment it resolves to a real path,
  // and an explicit reload would double-fire per file.
  property bool _dirsReady: false

  function _maybeFinishLoading() {
    if (root.loaded) return
    if (root._pendingBucketLoads > 0) return
    if (!root._dirsReady) return
    root.loaded = true
    rolloverAndWrite(root.openTasks, root._parseFailedBuckets)
    _loadArchivesForToday()
  }

  property var _ensureDirsProc: Process {
    id: ensureDirsProc
    command: ["mkdir", "-p", root.dataDir, root.archiveDir]
    running: false
    onExited: (exitCode, exitStatus) => {
      if (exitCode !== 0) {
        console.warn("sebastiangrant.dashboard: mkdir -p failed (exit code " + exitCode
          + ") for dataDir=" + root.dataDir + " archiveDir=" + root.archiveDir
          + " — storage may be unwritable or unavailable")
      }
      root._dirsReady = true
      root._maybeFinishLoading()
    }
  }

  function start() {
    if (!root.dataDir) return
    // Re-arm both startup gates every time dataDir is (re)set — not
    // reachable today since Main.qml only sets dataDir once, but this
    // makes the invariant hold for real rather than relying on dataDir
    // never changing again.
    root._pendingBucketLoads = 4
    root._dirsReady = false
    root.loaded = false
    root._parseFailedBuckets = {}
    // Deferred: dataDir is set from an async callback (Main.qml's config
    // FileView.onLoaded), and reading the derived root.archiveDir binding
    // synchronously within that same tick can observe a stale
    // not-yet-recomputed value, producing a `mkdir -p <dataDir> <stale>`
    // command that fails to create the archive directory. Qt.callLater
    // pushes the run to the next event-loop turn, by which point QML has
    // settled every dependent binding, so the Process's `command` array
    // reads the correct, final dataDir/archiveDir pair.
    Qt.callLater(function() {
      ensureDirsProc.running = true
    })
  }

  onDataDirChanged: start()

  property FileView todayFile: FileView {
    id: todayFile
    atomicWrites: true
    printErrors: false
    path: root.dataDir ? root.todayPath : ""
    onLoaded: root._fileRead("today", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("today", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save today: "
      + FileViewError.toString(error))
  }

  property FileView weekFile: FileView {
    id: weekFile
    atomicWrites: true
    printErrors: false
    path: root.dataDir ? root.weekPath : ""
    onLoaded: root._fileRead("thisweek", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("thisweek", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save thisweek: "
      + FileViewError.toString(error))
  }

  property FileView monthFile: FileView {
    id: monthFile
    atomicWrites: true
    printErrors: false
    path: root.dataDir ? root.monthPath : ""
    onLoaded: root._fileRead("thismonth", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("thismonth", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save thismonth: "
      + FileViewError.toString(error))
  }

  property FileView somedayFile: FileView {
    id: somedayFile
    atomicWrites: true
    printErrors: false
    path: root.dataDir ? root.somedayPath : ""
    onLoaded: root._fileRead("someday", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("someday", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save someday: "
      + FileViewError.toString(error))
  }

  property FileView archiveFile: FileView {
    id: archiveFile
    atomicWrites: true
    printErrors: false
    onLoaded: root._fileRead("archive", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("archive", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save archive: "
      + FileViewError.toString(error))
  }

  property FileView previousArchiveFile: FileView {
    id: previousArchiveFile
    atomicWrites: true
    printErrors: false
    onLoaded: root._fileRead("previousArchive", root.parseList(text()), false)
    onLoadFailed: (error) => root._fileRead("previousArchive", null, error === FileViewError.FileNotFound)
    onSaveFailed: (error) => console.warn("sebastiangrant.dashboard: failed to save previousArchive: "
      + FileViewError.toString(error))
  }
}
