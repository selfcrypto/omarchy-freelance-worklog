import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Model.js" as Model

// Worklog service: the one owner of the session state. The shell loads it
// once (keepLoaded); every bar widget reads `view` from here and calls the
// functions below, so the copies on each monitor never disagree.
//
// All data lives in files written only by worklog.py (fixed argv, one call at
// a time, each under `timeout`). The arguments go to the helper as JSON on
// stdin, never on its command line: other local users can read the process
// list, and the arguments carry summaries, tags, company names and terms.
// Every call returns the full view, assigned to `view` in one go; the running clock is derived here from the open
// segment's start, so nothing is written per second. A heartbeat every 20 s
// while running lets the next start tell a shell restart (keep running) from
// a shutdown or crash (pause at the last heartbeat).
//
// Automatic pauses: a locked screen (polled through Hyprland, the probe
// omarchy-hyprland-session-locked uses), idle without lock (IdleMonitor,
// back-dated so the idle minutes do not count), suspend (a jump in the 1 s
// tick). Nothing resumes on its own: on return the panel opens with the time
// away and asks what to do with it (`prompt`).
//
// NOTE: after editing this file run `omarchy restart shell`; a keepLoaded
// service is not replaced by the hot reload.
Item {
  id: root

  // Injected by omarchy-shell (the service loader).
  property var shell: null

  readonly property string pluginId: "io.github.selfcrypto.worklog"
  readonly property string home: Quickshell.env("HOME")
  readonly property string shellConfigPath: home + "/.config/omarchy/shell.json"
  readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("worklog.py")).replace(/^file:\/\//, ""))

  // ------------------------------------------------------------ settings

  property var fileConfig: null
  readonly property var entrySettings: {
    var layout = fileConfig && fileConfig.bar && fileConfig.bar.layout ? fileConfig.bar.layout : null
    if (!layout) return {}
    var sections = ["left", "center", "right"]
    for (var s = 0; s < sections.length; s++) {
      var entries = Array.isArray(layout[sections[s]]) ? layout[sections[s]] : []
      for (var i = 0; i < entries.length; i++) {
        if (entries[i] && entries[i].id === pluginId) return entries[i]
      }
    }
    return {}
  }
  function setting(key, fallback) {
    var v = entrySettings[key]
    return v === undefined || v === null || v === "" ? fallback : v
  }
  function numberSetting(key, fallback, min, max) {
    var n = Number(setting(key, fallback))
    return isFinite(n) ? Math.min(max, Math.max(min, n)) : fallback
  }
  function boolSetting(key, fallback) {
    var v = setting(key, fallback)
    return v === true || v === "true" ? true : (v === false || v === "false" ? false : fallback)
  }

  // Terms live in the data file (companies and their periods); the six v1
  // keys, when still in shell.json, only seed the first company.
  readonly property var legacy: {
    var out = {}
    var keys = ["weeklyTargetHours", "monthlyHours", "monthlyFee", "vatPercent", "standardRate", "currency"]
    for (var i = 0; i < keys.length; i++) {
      var v = entrySettings[keys[i]]
      if (v !== undefined && v !== null && v !== "") out[keys[i]] = v
    }
    return out
  }
  readonly property string currency: view && view.month ? view.month.currency : "€"
  readonly property bool pauseOnLock: boolSetting("pauseOnLock", true)
  readonly property int idlePauseMinutes: numberSetting("idlePauseMinutes", 15, 0, 120)
  readonly property real reminderHours: numberSetting("reminderHours", 4, 0, 12)
  readonly property bool showElapsed: boolSetting("showElapsed", true)
  readonly property string exportDir: String(setting("exportDir", "~/Documents/Worklog")).replace(/^~(?=\/|$)/, home)
  readonly property string reportLanguage: setting("reportLanguage", "en") === "es" ? "es" : "en"
  readonly property int reportRoundingMinutes: Number(setting("reportRoundingMinutes", 0)) === 15 ? 15 : 0
  readonly property bool reportShowDiscount: boolSetting("reportShowDiscount", true)
  readonly property bool reportHtml: boolSetting("reportHtml", true)

  readonly property string configJson: JSON.stringify({
    reportLanguage: reportLanguage, reportRoundingMinutes: reportRoundingMinutes,
    reportShowDiscount: reportShowDiscount, reportHtml: reportHtml, legacy: legacy
  })
  onConfigJsonChanged: if (ready) refresh()


  // ------------------------------------------------------------ state

  property var view: null
  readonly property bool ready: view !== null
  readonly property string sessionState: view ? view.state : "idle"
  readonly property string pauseReason: view ? view.pauseReason : ""
  readonly property bool announced: view ? view.announced : true
  property double nowMs: Date.now()
  property double lastTickMs: Date.now()
  property string bootId: ""
  property string lastError: ""
  property string lastErrorField: ""
  property bool locked: false
  // Set when the user is back from an automatic pause: { reason, awaySec,
  // since, id, pause }; id and pause (the view's active.pause, new for every
  // transition into paused) say which pause it asks about.
  property var prompt: null
  property double lastReminderMs: 0
  property double lastReviewToastMs: 0

  readonly property int sessionSec: view ? Model.sessionWorkedSec(view, nowMs) : 0
  readonly property int pauseSec: view ? Model.currentPauseSec(view, nowMs) : 0
  readonly property int todaySec: view ? view.today.workedSec + Model.openSec(view, nowMs, view.today.startAt) : 0
  readonly property var week: view ? Model.weekLive(view, nowMs) : null
  readonly property var month: view ? Model.monthLive(view, nowMs) : null

  // Companies: the one the track page shows and the next start uses.
  readonly property string currentCompany: view ? view.currentCompany : ""
  readonly property var currentCompanyInfo: view ? Model.companyOf(view, view.currentCompany) : null
  readonly property var activeCompanies: view ? Model.activeCompanies(view) : []
  readonly property bool severalCompanies: activeCompanies.length > 1
  readonly property var liveCompanyInfo: view && view.active ? Model.companyOf(view, view.active.company) : null

  // The page a summoned panel opens on (read once by the panel on open).
  property string requestedPage: ""

  // Opens the panel on the focused monitor through the shell's own summon.
  function openRequested(page) {
    requestedPage = page
    Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-shell", "shell", "summon", pluginId])
  }
  // A helper error the panel shows next to the field it names.
  signal refused(string error, string field)

  // ------------------------------------------------------------ helper

  // One call at a time through HelperRunner: bounded queue, each call settled
  // exactly once (failed start, deadline, output cap included).
  HelperRunner {
    id: helperRunner
    command: ["timeout", "-k", "3", "15", "python3", "-I", root.helper, "--stdin"]
  }
  readonly property bool helperBusy: helperRunner.busy

  // Reads and heartbeats waiting merge with a newer one; a draft replaces a
  // draft waiting last. A call over the queue's bound is refused on screen.
  // Each helper answer is handled once, then every caller's done gets it.
  function run(args, done) {
    var key = args[0] === "view" || args[0] === "heartbeat" || args[0] === "draft" ? args[0] : ""
    var reads = ["view", "month", "sessions", "heartbeat"].indexOf(args[0]) >= 0
    var payload = JSON.stringify(args.concat(["--config", configJson]))
    if (!helperRunner.run(payload, key, done || null, function(text, failure) { return root.handle(text, failure, reads) })) {
      var r = handle("", "busy: too many changes waiting; try again in a moment", true)
      if (Date.now() - lastBusyToastMs > 5000) {
        lastBusyToastMs = Date.now()
        notify("Hours Worked: busy", "Too many changes waiting; the last one was not saved")
      }
      if (done) done(r)
    }
  }
  property double lastBusyToastMs: 0

  // reads: the call changes nothing. A change whose helper failed, was
  // stopped or answered nothing readable may still have been written: say
  // so, and show what the files hold now.
  function handle(text, failure, reads) {
    var result = null
    if (!failure) {
      try { result = JSON.parse(String(text).trim().split("\n").pop()) } catch (e) { result = null }
      if (!result || typeof result !== "object") failure = "helper failed"
    }
    if (failure) {
      if (!reads && failure !== "helper failed to start" && failure.indexOf("busy") !== 0) {
        failure += "; the change may have been saved, check before trying again"
        Qt.callLater(root.refresh)
      }
      result = { ok: false, error: failure, field: "" }
    }
    if (result.ok && result.view) view = result.view
    if (result.ok) {
      lastError = ""
      lastErrorField = ""
    } else if (String(result.error).indexOf("no-op") !== 0) {
      lastError = String(result.error || "helper failed").slice(0, 200)
      lastErrorField = String(result.field || "")
      refused(lastError, lastErrorField)
    }
    if (result.ok && result.view && result.view.migrated)
      notify("Hours Worked: data upgraded", "Your sessions now belong to one company. Set its name, billing cycle and terms in the panel (C).")
    if (result.ok && result.view && result.view.recovered)
      notify("Hours Worked: data recovered", "An unreadable " + result.view.recovered.file + " was moved aside as " + result.view.recovered.movedTo)
    return result
  }

  function refresh() { run(["view"]) }

  function notify(title, body) {
    Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-notification-send", "-g", "󰔟", Model.clip(title, 80), Model.clip(body, 300)])
  }

  function isoAt(ms) { return new Date(ms).toISOString().replace(/\.\d{3}Z$/, "Z") }

  // ------------------------------------------------------------ actions

  function start(note) {
    if (sessionState === "ending") { openRequested("review"); return "no-op: ending" }
    if (sessionState === "paused") return resume()
    if (sessionState !== "idle") return "no-op: " + sessionState
    run(["start", "--boot-id", bootId].concat(note ? ["--note", String(note).slice(0, 2000)] : []))
    return "ok"
  }

  // Manual entry that runs on: earlier segments plus an open last one.
  function startWithSegments(segments, company, done) {
    run(["start", "--boot-id", bootId, "--segments", JSON.stringify(segments)].concat(company ? ["--company", company] : []), done)
  }

  // Start for a company named by id, name or tag; it becomes current.
  function startFor(company) {
    if (sessionState !== "idle") return "no-op: " + sessionState
    run(["start", "--boot-id", bootId, "--company", String(company)])
    return "ok"
  }

  // Continue the session that ended last: a new running session whose time is
  // merged into that record at confirm. id and base: the record the panel
  // offered (view.reopenable); one changed or replaced since is refused (field
  // "changed"). confirmed: the panel asked first; without it the helper
  // refuses a session that ended more than 3 hours ago (field "confirm").
  // gap: "work" counts the time since it ended, "pause" leaves it out.
  function reopen(id, base, confirmed, gap, done) {
    if (sessionState !== "idle") return "no-op: " + sessionState
    run(["reopen", "--boot-id", bootId, "--gap", gap === "pause" ? "pause" : "work"].concat(id ? ["--id", String(id)] : []).concat(base ? ["--base", String(base)] : [])
      .concat(confirmed ? ["--confirmed"] : []), done)
    return "ok"
  }

  // The form's save on a live session: times, draft and company in one write.
  // base: the session's editBase when the form opened; a changed session is refused.
  function editActive(base, segments, summary, tags, company, done) {
    run(["edit-active", "--base", String(base), "--segments", JSON.stringify(segments), "--summary", String(summary || ""), "--tags", String(tags || "")]
      .concat(company ? ["--company", String(company)] : []), done)
  }

  // The current company; with a live session, the session moves to it too.
  function useCompany(company, done) {
    if (view && view.active && sessionState !== "idle") run(["edit-active", "--company", String(company)], done)
    else run(["company", "--action", "use", "--id", String(company)], done)
  }

  // action: add (args name, tag, cycleDay), rename (id, name, tag, cycleDay),
  // use, archive, unarchive, delete (id).
  function company(action, args, done) {
    var a = ["company", "--action", action]
    if (args.id) a = a.concat(["--id", String(args.id)])
    if (args.name !== undefined) a = a.concat(["--name", String(args.name)])
    if (args.tag !== undefined) a = a.concat(["--tag", String(args.tag)])
    if (args.cycleDay !== undefined) a = a.concat(["--cycle-day", String(args.cycleDay)])
    if (args.base) a = a.concat(["--base", String(args.base)])
    run(a, done)
  }

  // action: set (id, from, terms, replace), delete (id, from).
  function contract(action, args, done) {
    var a = ["contract", "--action", action, "--id", String(args.id), "--from", String(args.from)]
    if (args.terms) a = a.concat(["--terms", JSON.stringify(args.terms)])
    if (args.replace && args.replace !== args.from) a = a.concat(["--replace", String(args.replace)])
    if (args.base) a = a.concat(["--base", String(args.base)])
    run(a, done)
  }

  // Hours over the package in one cycle: action "waive" or "bill".
  function overage(action, company, key, done) { run(["overage", "--action", action, "--id", String(company), "--month", String(key)], done) }
  // The extra hour rate of one cycle alone; an empty rate goes back to the terms' rate.
  function overageRate(company, key, rate, done) {
    var a = ["overage", "--action", "rate", "--id", String(company), "--month", String(key)]
    if (rate !== "" && rate !== null && rate !== undefined) a = a.concat(["--rate", String(rate)])
    run(a, done)
  }

  // The month page: key YYYY-MM or "this", company id or "all".
  function monthData(key, company, done) { run(["month", "--month", key || "this", "--company", company || "all"], done) }

  function pause(reason, atMs) {
    if (sessionState !== "running") return "no-op: " + sessionState
    var args = ["pause", "--reason", reason || "manual"]
    if (atMs) args = args.concat(["--at", isoAt(atMs)])
    run(args)
    return "ok"
  }

  // p: the away prompt answered, whose session and pause the helper checks
  // under its lock. Without it (IPC, the pill) the current session resumes.
  function resume(p, done) {
    prompt = null
    if (p) { promptRun(["resume"], p, done); return "ok" }
    if (sessionState === "ending") { run(["back"]); return "ok" }
    if (sessionState !== "paused") return "no-op: " + sessionState
    run(["resume"])
    return "ok"
  }

  // The away time counts as work: the paused segment runs on.
  function unpause(p, done) {
    prompt = null
    if (p) { promptRun(["unpause"], p, done); return "ok" }
    if (sessionState !== "paused") return "no-op: " + sessionState
    run(["unpause"])
    return "ok"
  }

  function keepPaused(p, done) {
    prompt = null
    if (p) promptRun(["announce"], p, done)
    else run(["announce"])
  }

  // An answer to the away prompt carries its session id and paused segment.
  // Any failure (another pause by now, an overlap, a helper or queue failure)
  // is said, the view is read again, and while that pause still waits for an
  // answer the prompt shown stays; otherwise it is rebuilt for the pause in
  // force, or none is left.
  function promptRun(args, p, done, then) {
    run(args.concat(["--id", String(p.id || ""), "--pause", String(p.pause || "")]), function(r) {
      if (r && r.ok) {
        if (then) then(r)
        if (done) done(r)
        return
      }
      // A full queue is already said by run().
      var said = String(r.error).indexOf("no-op") === 0 || String(r.error).indexOf("busy") === 0
      if (!said) root.notify("Hours Worked", r.error)
      root.run(["view"], function() {
        root.prompt = root.autoPaused && root.promptCurrent(p) ? p : null
        root.checkReturn()
        if (done) done(r)
      })
    })
  }

  function toggle() {
    if (sessionState === "idle") return start("")
    if (sessionState === "running") return pause("manual", 0)
    if (sessionState === "paused") return resume()
    openRequested("review")
    return "no-op: ending"
  }

  function stop(p, done) {
    prompt = null
    if (p) { promptRun(["stop"], p, done, function() { root.openRequested("review") }); return "ok" }
    if (sessionState === "ending") { openRequested("review"); return "no-op: ending" }
    if (sessionState !== "running" && sessionState !== "paused") return "no-op: " + sessionState
    run(["stop"], function(r) { if (r.ok) root.openRequested("review") })
    return "ok"
  }

  // id: the session the review loaded; the helper refuses when another one is
  // ending by then. Without it the command acts on the current session.
  function back(id, done) {
    if (sessionState === "ending") run(["back"].concat(id ? ["--id", String(id)] : []), done)
  }

  // id: the session whose form typed the draft; a session that replaced it
  // before this panel saw the change is refused. base: the draftBase its review
  // loaded; refused when the record the session continues was edited since.
  function saveDraft(summary, tags, id, done, base) {
    if (sessionState === "idle") return
    run(["draft"].concat(id ? ["--id", String(id)] : []).concat(base ? ["--base", String(base)] : [])
      .concat(["--summary", String(summary || "").slice(0, 2000), "--tags", String(tags || "")]), done)
  }

  // null summary or tags: the helper uses the saved draft (IPC confirm).
  // billIn: the key of the cycle that bills the session, "" for the cycle of its dates.
  // base: the review's reviewBase; a session changed since is refused.
  function confirm(summary, tags, segments, done, company, billIn, base) {
    var args = ["confirm"]
    if (base) args = args.concat(["--base", String(base)])
    if (billIn !== null && billIn !== undefined) args = args.concat(["--bill-in", String(billIn)])
    if (company) args = args.concat(["--company", String(company)])
    if (summary !== null && summary !== undefined) args = args.concat(["--summary", String(summary)])
    if (tags !== null && tags !== undefined) args = args.concat(["--tags", String(tags)])
    if (segments) args = args.concat(["--segments", JSON.stringify(segments)])
    run(args, done)
  }

  // id: the session the panel's confirmation asked about; the helper refuses
  // when another one is active. IPC sends none: it discards the current one.
  function discard(done, id) {
    prompt = null
    run(["discard"].concat(id ? ["--id", String(id)] : []), done)
  }

  function addSession(segments, summary, tags, done, company, billIn) {
    run(["add", "--segments", JSON.stringify(segments), "--summary", String(summary || ""), "--tags", String(tags || "")]
      .concat(company ? ["--company", String(company)] : []).concat(["--bill-in", String(billIn || "")]), done)
  }

  // base: the session row's base; a session changed since is refused.
  function updateSession(id, segments, summary, tags, done, company, billIn, base) {
    run(["update", "--id", String(id), "--segments", JSON.stringify(segments), "--summary", String(summary || ""), "--tags", String(tags || "")]
      .concat(company ? ["--company", String(company)] : []).concat(["--bill-in", String(billIn || "")])
      .concat(base ? ["--base", String(base)] : []), done)
  }

  // base: the row the delete dialog opened on; a session changed since is refused.
  function deleteSession(id, done, base) {
    run(["delete", "--id", String(id)].concat(base ? ["--base", String(base)] : []), done)
  }

  // kind "week" with a key YYYY-Www or "this".
  function sessions(kind, key, done) { run(["sessions", "--" + kind, key || "this"], done) }

  // kind "week" or "month"; key "this", YYYY-Www or YYYY-MM; company an id,
  // "all", or empty for the default (week: all, month: the current company).
  function exportPeriod(kind, key, company, done) {
    var args = ["export", "--" + kind, key || "this", "--out", exportDir].concat(company ? ["--company", String(company)] : [])
    run(args, function(r) {
      if (r.ok) {
        // Counts only: notification text is passed on a command line.
        var files = r.export.reports ? r.export.reports : [r.export]
        root.notify("Hours Worked: exported", files.length
          ? r.export.sessions + " sessions, " + files.length + (files.length === 1 ? " report in " : " reports in ") + exportDir.replace(root.home, "~")
          : "Nothing to export")
      } else root.notify("Hours Worked: export failed", r.error)
      if (done) done(r)
    })
  }

  // The track page showed the pause of this view: it is announced, unless
  // another session or another pause is in force when the helper runs.
  function announce() {
    if (announced || !view || !view.active) return
    run(["announce", "--id", String(view.active.id), "--pause", String(view.active.pause || "")])
  }

  // ------------------------------------------------------------ automatic pauses

  readonly property bool autoPaused: sessionState === "paused" && !announced
    && (pauseReason === "lock" || pauseReason === "idle" || pauseReason === "suspend" || pauseReason === "restart")

  // The prompt still asks about the pause in force: same session, same pause.
  function promptCurrent(p) {
    var a = view ? view.active : null
    return sessionState === "paused" && !!a && a.id === p.id && !!a.pause && a.pause === p.pause
  }

  // Back at the machine after an automatic pause: ask, once.
  function checkReturn() {
    if (!autoPaused || prompt !== null || locked) return
    if (idleMonitor && idleMonitor.isIdle) return
    prompt = { reason: pauseReason, awaySec: pauseSec, since: view.active.lastEnd,
      id: view.active.id, pause: view.active.pause || "" }
    openRequested("away")
  }

  Timer {
    interval: 1000
    repeat: true
    running: true
    onTriggered: {
      var now = Date.now()
      // A tick that comes far too late means the machine was asleep.
      if (now - root.lastTickMs > 90000 && root.sessionState === "running")
        root.pause("suspend", root.lastTickMs)
      root.lastTickMs = now
      root.nowMs = now
      // Day, week and month totals come from the helper: re-read them when
      // the local date changes, whatever the session state.
      var day = Model.localDateKey(now)
      if (root.view && day !== root.view.today.date && !root.helperBusy) root.refresh()
      // An edit can move the end of the paused segment under the prompt.
      // Another session or another pause by now: ask again about that one.
      if (root.prompt && root.promptCurrent(root.prompt))
        root.prompt = Object.assign({}, root.prompt, { awaySec: root.pauseSec, since: root.view.active.lastEnd })
      else if (root.prompt) { root.prompt = null; root.checkReturn() }
      root.remind(now)
    }
  }

  function remind(now) {
    if (sessionState === "running" && reminderHours > 0 && view.active.openStart) {
      var open = (now - Date.parse(view.active.openStart)) / 1000
      if (open >= reminderHours * 3600 && now - lastReminderMs >= 3600000) {
        lastReminderMs = now
        notify("Hours Worked: still working?", "Running " + Model.fmtDuration(sessionSec) + " since " + Model.localHM(view.active.since))
      }
    }
    if (sessionState === "ending" && view.active.lastEnd && now - Date.parse(view.active.lastEnd) > 86400000 && now - lastReviewToastMs > 86400000) {
      lastReviewToastMs = now
      notify("Hours Worked", "A session is waiting for review")
    }
  }

  Timer {
    interval: 20000
    repeat: true
    running: root.sessionState === "running"
    onTriggered: root.run(["heartbeat", "--boot-id", root.bootId])
  }

  // Lock: polled while it matters (running, or waiting for the user to come
  // back). Exit 0 locked, 1 unlocked, 2 undetermined (treated as unlocked).
  Timer {
    interval: 5000
    repeat: true
    running: (root.sessionState === "running" && root.pauseOnLock) || root.autoPaused
    triggeredOnStart: true
    onTriggered: if (!lockProbe.running) lockProbe.running = true
  }

  Process {
    id: lockProbe
    property bool launched: false
    command: ["timeout", "-k", "2", "4", "omarchy-hyprland-session-locked"]
    onStarted: launched = true
    // A probe that cannot start says nothing: undetermined, as exit 2.
    onRunningChanged: {
      if (running) return
      if (!launched) { root.locked = false; root.checkReturn() }
      launched = false
    }
    onExited: function(exitCode) {
      root.locked = exitCode === 0
      if (root.locked && root.sessionState === "running" && root.pauseOnLock) root.pause("lock", Date.now())
      else root.checkReturn()
    }
  }

  // Quickshell 0.3.1: an IdleMonitor whose timeout changes goes deaf, so a new
  // one is created for each setting value and the old one destroyed.
  property var idleMonitor: null
  property int idleMonitorTimeout: 0

  Component {
    id: idleComponent
    IdleMonitor {
      property bool retired: false
      respectInhibitors: true
      onIsIdleChanged: if (!retired) root.idleChanged(isIdle, timeout)
    }
  }

  function armIdle() {
    var want = idlePauseMinutes * 60
    if (idleMonitor && idleMonitorTimeout === want) return
    if (idleMonitor) {
      idleMonitor.retired = true
      idleMonitor.destroy()
      idleMonitor = null
    }
    idleMonitorTimeout = want
    if (want > 0) idleMonitor = idleComponent.createObject(root, { timeout: want })
  }
  onIdlePauseMinutesChanged: armIdle()

  function idleChanged(idle, timeoutSec) {
    if (idle && sessionState === "running") pause("idle", Date.now() - timeoutSec * 1000)
    else if (!idle) checkReturn()
  }

  // ------------------------------------------------------------ files

  FileView {
    id: shellConfigFile
    path: root.shellConfigPath
    watchChanges: true
    printErrors: false
    onLoaded: {
      try { root.fileConfig = JSON.parse(text()) } catch (e) { root.fileConfig = null }
    }
    onLoadFailed: root.fileConfig = null
    onFileChanged: reload()
  }

  // Changes made outside this service (the helper run by hand, a restore
  // from backups/) show up within a second. Own writes trigger a read too,
  // which is cheap and writes nothing.
  // Same lookup as the helper's data_dir().
  readonly property string dataDir: Quickshell.env("WORKLOG_DATA_DIR")
    || (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/omarchy-worklog"
  Timer {
    id: outsideChange
    interval: 800
    onTriggered: if (!root.helperBusy) root.refresh()
  }
  FileView {
    path: root.dataDir + "/active.json"
    // Watched only: the contents are the helper's to read, never loaded here.
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: outsideChange.restart()
  }
  FileView {
    path: root.dataDir + "/worklog.json"
    // Watched only: the contents are the helper's to read, never loaded here.
    preload: false
    watchChanges: true
    printErrors: false
    onFileChanged: outsideChange.restart()
  }

  FileView {
    id: bootIdFile
    path: "/proc/sys/kernel/random/boot_id"
    printErrors: false
    onLoaded: {
      root.bootId = String(text()).trim().slice(0, 64)
      root.run(["recover", "--boot-id", root.bootId], function(r) {
        if (r.ok && r.recovery && r.recovery.reason === "restart")
          root.notify("Hours Worked: paused", "Session paused at " + Model.localHM(r.recovery.at) + " (shutdown)")
        root.armIdle()
      })
    }
    onLoadFailed: {
      root.run(["recover"])
      root.armIdle()
    }
  }

  // ------------------------------------------------------------ IPC

  IpcHandler {
    target: "worklog"

    function start(): string { return root.start("") }
    function startWith(note: string): string { return root.start(note) }
    function pause(): string { return root.pause("manual", 0) }
    function resume(): string { return root.resume() }
    function toggle(): string { return root.toggle() }
    function stop(): string { return root.stop() }
    function confirm(): string {
      if (root.sessionState !== "ending") return "no-op: " + root.sessionState
      root.confirm(null, null, null, function(r) {
        if (!r.ok) root.notify("Hours Worked: not confirmed", r.error)
      })
      return "ok"
    }
    function discard(): string {
      if (root.sessionState === "idle") return "no-op: idle"
      root.discard(null)
      return "ok"
    }
    // The session that ended last, unasked, the time since counted as work:
    // one that ended more than 3 hours ago is left to the panel, which asks first.
    function reopen(): string {
      return root.reopen("", "", false, "work", function(r) {
        if (r.ok) return
        if (r.field === "confirm") root.notify("Hours Worked: not reopened", "It ended more than 3 hours ago. Reopen it from the panel")
        else if (String(r.error).indexOf("no-op") !== 0 && String(r.error).indexOf("busy") !== 0) root.notify("Hours Worked: not reopened", r.error)
      })
    }
    function startFor(company: string): string { return root.startFor(company) }
    function useCompany(company: string): string { root.useCompany(company, null); return "ok" }
    function company(): string {
      var c = root.currentCompanyInfo
      return c ? c.name + " (" + c.id + ") · " + Model.cycleName(c.cycleDay) : ""
    }
    function companies(): string {
      var list = root.view ? root.view.companies.slice(0, 100) : []
      return JSON.stringify(list.map(function(c) {
        return { id: c.id, name: c.name, tag: c.tag, archived: c.archived, cycleDay: c.cycleDay, current: c.id === root.currentCompany }
      }))
    }
    function status(): string {
      var c = root.currentCompanyInfo
      return JSON.stringify({
        company: root.currentCompany, companyName: c ? c.name : "", billing: root.view ? root.view.month.billing : "",
        cycle: root.view ? root.view.month.label : "",
        state: root.sessionState, pauseReason: root.pauseReason, elapsedSec: root.sessionSec, pausedSec: root.pauseSec,
        since: root.view && root.view.active ? root.view.active.since : null, todaySec: root.todaySec,
        weekSec: root.week ? root.week.workedSec : 0, weekTargetSec: root.week ? root.week.targetSec : 0,
        monthSec: root.month ? root.month.workedSec : 0, monthTargetSec: root.month ? root.month.targetSec : 0,
        locked: root.locked, error: root.lastError
      })
    }
    function week(): string { return root.week ? Model.weekLine(root.week) : "" }
    function month(): string {
      if (!root.month) return ""
      var c = root.currentCompanyInfo
      return Model.monthLine(root.month) + (root.month.billing === "package" && !root.month.finished ? " · " + Model.paceLine(root.month) : "")
        + " · " + (c ? c.name : "") + " · " + root.view.month.label
    }
    // The weekly guide of the current company's terms in force today (edited
    // in place: a guide change is no reason for a new period).
    function target(hours: string): string {
      var n = Number(hours)
      if (!isFinite(n) || n < 0 || n > 80) return "hours 0 to 80"
      var c = root.currentCompanyInfo
      if (!c || !c.inForce) return "no terms in force today"
      var terms = Object.assign({}, c.inForce, { weeklyGuideHours: n })
      delete terms.from
      // base: terms changed since the view was read are refused, not overwritten.
      root.contract("set", { id: c.id, from: c.inForce.from, terms: terms, base: c.base }, function(r) {
        if (!r.ok) root.notify("Hours Worked: weekly guide not set", r.error)
      })
      return "ok"
    }
    function exportWeek(): string { root.exportPeriod("week", "this", "", null); return "ok" }
    function exportMonth(): string { root.exportPeriod("month", "this", root.currentCompany, null); return "ok" }
    function exportPeriod(kind: string, key: string): string {
      if (kind !== "week" && kind !== "month") return "kind: week or month"
      root.exportPeriod(kind, key, kind === "month" ? root.currentCompany : "", null)
      return "ok"
    }
    function exportFor(kind: string, key: string, company: string): string {
      if (kind !== "week" && kind !== "month") return "kind: week or month"
      root.exportPeriod(kind, key, company, null)
      return "ok"
    }
    function refresh(): string { root.refresh(); return "ok" }
    function probe(): string { return JSON.stringify({ locked: root.locked, idle: root.idleMonitor ? root.idleMonitor.isIdle : null, idleTimeout: root.idleMonitorTimeout, bootId: root.bootId }) }
  }
}
