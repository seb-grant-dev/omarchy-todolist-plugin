function toISODate(date) {
  var y = date.getFullYear()
  var m = String(date.getMonth() + 1).padStart(2, "0")
  var d = String(date.getDate()).padStart(2, "0")
  return y + "-" + m + "-" + d
}

function parseISODate(str) {
  var parts = String(str || "").split("-")
  if (parts.length !== 3) return null
  var y = parseInt(parts[0], 10)
  var m = parseInt(parts[1], 10)
  var d = parseInt(parts[2], 10)
  if (!y || !m || !d) return null
  return new Date(y, m - 1, d)
}

function startOfISOWeek(date) {
  var day = date.getDay() // 0=Sun..6=Sat
  var diffToMonday = day === 0 ? -6 : 1 - day
  return new Date(date.getFullYear(), date.getMonth(), date.getDate() + diffToMonday)
}

function endOfISOWeek(date) {
  var monday = startOfISOWeek(date)
  return new Date(monday.getFullYear(), monday.getMonth(), monday.getDate() + 6)
}

function endOfMonth(date) {
  return new Date(date.getFullYear(), date.getMonth() + 1, 0)
}

function bucketFor(dueDateStr, today) {
  if (!dueDateStr) return "someday"
  var due = parseISODate(dueDateStr)
  if (!due) return "someday"

  var todayISO = toISODate(today)
  var dueISO = toISODate(due)

  if (dueISO <= todayISO) return "today"
  if (dueISO <= toISODate(endOfISOWeek(today))) return "thisweek"
  if (dueISO <= toISODate(endOfMonth(today))) return "thismonth"
  return "someday"
}

function recentCompleted(tasks, now, days) {
  var cutoff = now.getTime() - days * 24 * 60 * 60 * 1000
  return tasks
    .filter(function(t) { return t.completedAt && new Date(t.completedAt).getTime() >= cutoff })
    .sort(function(a, b) { return new Date(b.completedAt).getTime() - new Date(a.completedAt).getTime() })
}

// Accepts numeric day/month/year patterns only ("dd/MM/yyyy", "M/d/yy") and
// forces a 4-digit year, since a 2-digit one is ambiguous for a due date.
// Returns null for anything else (month names, missing parts, lowercase "mm").
function normalizeDateFormat(fmt) {
  var s = String(fmt || "").trim()
  var groups = s.match(/[A-Za-z]+/g) || []
  if (groups.length !== 3) return null
  var seen = ""
  for (var i = 0; i < groups.length; i++) {
    if (!/^(d{1,2}|M{1,2}|y{1,4})$/.test(groups[i])) return null
    seen += groups[i].charAt(0)
  }
  if (seen.split("").sort().join("") !== "Mdy") return null
  return s.replace(/y+/, "yyyy")
}

function formatDate(iso, fmt) {
  if (!iso) return ""
  var date = parseISODate(iso)
  if (!date) return String(iso)
  return fmt.replace(/d+|M+|y+/g, function(group) {
    if (group.charAt(0) === "y") return String(date.getFullYear()).padStart(4, "0")
    var n = group.charAt(0) === "d" ? date.getDate() : date.getMonth() + 1
    return String(n).padStart(group.length, "0")
  })
}

// Order comes from fmt; separators, leading zeros and 2-digit years are
// lenient. Empty text is valid and means "no due date".
function parseTypedDate(text, fmt) {
  var s = String(text || "").trim()
  if (!s) return { ok: true, iso: null }
  var bad = { ok: false, iso: null }
  var m = s.match(/^(\d+)[^0-9A-Za-z]+(\d+)[^0-9A-Za-z]+(\d+)[^0-9A-Za-z]*$/)
  if (!m) return bad
  var order = fmt.match(/d+|M+|y+/g)
  var part = {}
  for (var i = 0; i < 3; i++) part[order[i].charAt(0)] = m[i + 1]
  if (part.d.length > 2 || part.M.length > 2) return bad
  if (part.y.length !== 2 && part.y.length !== 4) return bad
  var y = Number(part.y) + (part.y.length === 2 ? 2000 : 0)
  var date = new Date(y, Number(part.M) - 1, Number(part.d))
  // Date rolls 31 Feb into March; reject anything that didn't survive intact.
  if (date.getFullYear() !== y || date.getMonth() !== Number(part.M) - 1
      || date.getDate() !== Number(part.d)) return bad
  return { ok: true, iso: toISODate(date) }
}

function monthKey(date) {
  return toISODate(date).slice(0, 7)
}

function previousMonthKey(key) {
  var parts = key.split("-")
  return monthKey(new Date(Number(parts[0]), Number(parts[1]) - 2, 1))
}

// Distinct project names, alphabetical. Names differing only in case count as
// one; the first spelling seen wins.
function projectNames(tasks) {
  var seen = {}
  for (var i = 0; i < tasks.length; i++) {
    var name = String(tasks[i].project || "").trim()
    if (name && !seen["k" + name.toLowerCase()]) seen["k" + name.toLowerCase()] = name
  }
  return Object.keys(seen).map(function(k) { return seen[k] })
    .sort(function(a, b) { return a.toLowerCase().localeCompare(b.toLowerCase()) })
}

// Trims, and reuses an existing project's spelling. Returns null for "none".
function cleanProject(name, names) {
  var s = String(name || "").trim()
  for (var i = 0; i < names.length; i++) {
    if (names[i].toLowerCase() === s.toLowerCase()) return names[i]
  }
  return s || null
}

// Suggestions for what's been typed. Nothing to suggest once it's an exact name.
function matchProjects(names, typed) {
  var s = String(typed || "").trim().toLowerCase()
  if (names.some(function(n) { return n.toLowerCase() === s })) return []
  return names.filter(function(n) { return n.toLowerCase().indexOf(s) !== -1 })
}

// Earliest due date first, undated last; ties keep their existing order.
function byDueDate(tasks) {
  return tasks.map(function(t, i) { return { t: t, i: i } }).sort(function(a, b) {
    var x = a.t.dueDate || "9999-99-99"
    var y = b.t.dueDate || "9999-99-99"
    return x < y ? -1 : x > y ? 1 : a.i - b.i
  }).map(function(e) { return e.t })
}

function groupByProject(tasks) {
  var names = projectNames(tasks)
  var groups = names.map(function(name) {
    return { title: name, tasks: byDueDate(tasks.filter(function(t) {
      return cleanProject(t.project, names) === name
    })) }
  })
  var rest = tasks.filter(function(t) { return !cleanProject(t.project, names) })
  if (rest.length > 0) groups.push({ title: "No project", tasks: byDueDate(rest) })
  return groups
}

function tasksByDate(tasks) {
  var out = {}
  for (var i = 0; i < tasks.length; i++) {
    var due = tasks[i].dueDate
    if (!due) continue
    if (!out[due]) out[due] = []
    out[due].push(tasks[i])
  }
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    toISODate: toISODate,
    parseISODate: parseISODate,
    startOfISOWeek: startOfISOWeek,
    endOfISOWeek: endOfISOWeek,
    endOfMonth: endOfMonth,
    bucketFor: bucketFor,
    recentCompleted: recentCompleted,
    normalizeDateFormat: normalizeDateFormat,
    formatDate: formatDate,
    parseTypedDate: parseTypedDate,
    monthKey: monthKey,
    previousMonthKey: previousMonthKey,
    projectNames: projectNames,
    cleanProject: cleanProject,
    matchProjects: matchProjects,
    groupByProject: groupByProject,
    tasksByDate: tasksByDate
  }
}
