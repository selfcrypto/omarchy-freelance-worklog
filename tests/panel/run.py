"""Panel forms across a close: the real Panel.qml under qs, offscreen, with a
fake shared service fed views from the real helper on scratch data.
python3 tests/panel/run.py

Checks:
- a new-session form is still there after a close, the keyboard back in the field it was in
- a review whose session moved on while closed (another panel resumed and
  ended it) opens fresh with the session's real times and sends its reviewBase
- a session edit kept across a close sends the base it loaded, so the helper
  refuses it once the session changed elsewhere (tests/test_worklog.py)
- a discard dialog opened on one session and confirmed after another replaced
  it sends the first session's id, and the helper's refusal reaches a toast
- a review whose session was replaced by another ending one (no idle view in
  between) leaves for Track, and its Discard sends the reviewed session's id
- the delete dialogs of the edit form, a history row and a month row send the
  base of the row they opened on, and the helper's refusal reaches a toast
- the review's autosave and Back send the reviewed session's id, and a refusal
  reaches a toast and leaves the review; a pending autosave is dropped when a
  replacement makes the review leave, and sent at once when the panel closes
- a kept review takes the draft another panel wrote since, on reopen
- text typed in the review and left with Esc before the autosave is sent at
  once with the session's id and shown when the review opens again; a review
  loaded again keeps the text it sent
- a review whose record was edited elsewhere since: its confirm and autosave
  send the bases it loaded and are refused, the review opened again shows the
  edited text, and a pending autosave never puts the old text back in the form
- the away prompt's four answers send the prompt shown; a refusal with nothing
  left to ask goes to Track, one with a rebuilt prompt stays, and Stay paused
  reaches Track (and its announce) only after the helper agreed
- Reopen opens a page that asks how to count the time since the session
  ended; Count it as work and Resume now send the id and base of the record
  the page opened on with the confirmation and their gap (work, pause), a
  refusal reaches a toast and Track; Esc sends nothing; a session that ended
  under a minute ago reopens at once with the time counted as work
- the review of a reopened session keeps a segment under a minute that joins
  the record, alone or before a longer one, leaves a separate one out and says
  so; the real helper stores for the rows the panel sent what it stores for
  the whole session
- the pill shows a continuation's time with its record's and its start, as
  the live card; Recent leaves out the continued record
- the real Service.qml (its helper calls intercepted): an away answer carries
  the prompt's session id and paused segment, a refusal says so, reads the
  view again and asks about the pause in force; a prompt whose pause ended
  elsewhere is rebuilt by the clock; IPC resume stays a one-shot command; the
  track page's announce names the pause of its view
- the real Panel.qml on the real Service.qml: an away answer refused for an
  overlap, stopped at the helper's deadline or refused by a full queue keeps
  the prompt shown and the away page, says so, and announces nothing; one
  whose pause ended elsewhere goes to Track without an announce; two panels
  whose queued drafts merged: the one whose text was not written takes the
  stored draft when it reopens
"""
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parents[2]
SHELL = pathlib.Path("/usr/share/omarchy/shell")

# Offscreen has no layer-shell backend: the stock panel's open and focus
# lifecycle in a FloatingWindow. Compositor focus is not tested here.
KEYBOARD_PANEL = """import QtQuick
import Quickshell
FloatingWindow {
  id: root
  property Item anchorItem
  property QtObject bar
  property var owner
  property bool open: false
  property bool focusPrimed: false
  property Item focusTarget
  property int contentWidth: 400
  property int contentHeight: 700
  implicitWidth: contentWidth
  implicitHeight: contentHeight
  visible: open
  function fittedContentWidth(w) { return w }
  function fittedContentHeight(h, cap) { return Math.min(h, cap) }
  function beginFocusPrime() {}
  onOpenChanged: if (open && focusTarget) Qt.callLater(function() {
    if (root.open && root.focusTarget) root.focusTarget.forceActiveFocus()
  })
}
"""

SHELL_QML = """import QtQuick
import Quickshell
ShellRoot {
  id: test
  property var views: __VIEWS__
  property var awayPrompt: ({ reason: "idle", awaySec: 600, since: views.pausedA.active.lastEnd, id: views.pausedA.active.id,
    pause: views.pausedA.active.pause })
  QtObject {
    id: svc
    property bool ready: true
    property var view: test.views.start
    property string sessionState: view.state
    property double nowMs: Date.parse("2026-11-25T12:00:00Z")
    property var week: view.week
    property var month: view.month
    property string currency: "€"
    property string exportDir: "/tmp/worklog-reports"
    property string currentCompany: view.currentCompany
    property bool severalCompanies: false
    property var prompt: null
    property string requestedPage: ""
    property bool autoPaused: false
    property bool showElapsed: true
    property real sessionSec: 0
    property real pauseSec: 0
    property real todaySec: 0
    property string pauseReason: ""
    property bool logAnnounce: false
    function announce() { if (logAnnounce) console.log("PROBE announce") }
    // Away answers: the fake helper refuses ("changed"), refuses after the
    // service rebuilt the prompt ("rebuilt"), or agrees ("ok").
    property string awayAnswer: "changed"
    function away(name, p, done) {
      console.log("PROBE", name, "prompt", p && p === test.awayPrompt ? "shown" : "none")
      prompt = null
      if (awayAnswer === "rebuilt") prompt = test.awayPrompt
      if (done) done(awayAnswer === "ok" ? { ok: true } : { ok: false, error: "The pause changed. Nothing was done.", field: "changed" })
      return "ok"
    }
    function resume(p, done) { return away("resume", p, done) }
    function unpause(p, done) { return away("unpause", p, done) }
    function keepPaused(p, done) { return away("keep", p, done) }
    function stop(p, done) { return away("stop", p, done) }
    property string draftAnswer: "changed"
    // The record a review continues, edited elsewhere: the fake helper
    // refuses the draft and the confirm of a review loaded before the edit,
    // a moment later.
    property bool continued: false
    function loadedBase(base, key) {
      return base === test.views.contOld.active[key] ? "before the edit" : (base === test.views.contEdited.active[key] ? "after the edit" : "other")
    }
    // An accepted draft lands in the view a moment later, as the helper's answer does.
    function saveDraft(summary, tags, id, done, base) {
      if (continued) {
        console.log("PROBE draft", loadedBase(base, "draftBase"), "summary", summary)
        Qt.callLater(function() { done({ ok: false, error: "The session changed. The summary was not saved.", field: "changed" }) })
        return
      }
      console.log("PROBE draft id", (id === test.views.endA.active.id ? "reviewed" : (id ? "other" : "none")) + (summary ? " summary " + summary : ""))
      if (draftAnswer !== "ok") {
        if (done) done({ ok: false, error: "The session changed. The summary was not saved.", field: "changed" })
        return
      }
      var v = JSON.parse(JSON.stringify(test.views.endA))
      v.active.draft = { summary: summary, tags: String(tags).split(",").map(function(t) { return t.trim() }).filter(function(t) { return t }) }
      Qt.callLater(function() { svc.view = v; if (done) done({ ok: true, view: v }) })
    }
    function back(id, done) {
      console.log("PROBE back id", id === test.views.endA.active.id ? "reviewed" : (id ? "other" : "none"))
      if (done) done({ ok: false, error: "The session changed. Nothing was reopened.", field: "changed" })
    }
    function serviceFor(id) { return svc }
    property bool logSegments: false
    function confirm(summary, tags, segments, done, company, billIn, base) {
      if (continued) {
        console.log("PROBE confirm", loadedBase(base, "reviewBase"), "summary", summary, "tags", tags, "company", company === view.active.company ? "shown" : "other")
        done({ ok: false, error: "The session changed elsewhere. Open it again.", field: "segments" })
        return
      }
      if (logSegments) { console.log("PROBE segments", JSON.stringify(segments)); return }
      console.log("PROBE confirm rows", segments.length, "base", base === test.views.ended.active.reviewBase ? "current" : "other")
    }
    function updateSession(id, segments, summary, tags, done, company, billIn, base) {
      console.log("PROBE update base", base === test.views.saved.recent[0].base ? "loaded" : "other")
    }
    function discard(done, id) {
      console.log("PROBE discard id", id === test.views.first.active.id ? "asked"
        : (id === test.views.endA.active.id ? "reviewed" : (id === test.views.endB.active.id ? "replacement" : "none")))
      done({ ok: false, error: "The session changed. Nothing was discarded.", field: "changed" })
    }
    function deleteSession(id, done, base) {
      console.log("PROBE delete", id === test.views.saved.recent[0].id ? "saved" : "other",
        "base", base === test.views.saved.recent[0].base ? "loaded" : (base ? "other" : "none"))
      done({ ok: false, error: "The session changed elsewhere. Open it again.", field: "segments" })
    }
    // The fake helper refuses every reopen as if the record changed since.
    function reopen(id, base, confirmed, gap, done) {
      var shown = test.views.reopenLate.reopenable
      console.log("PROBE reopen id", id === shown.id ? "shown" : (id ? "other" : "none"), "base", base === shown.base ? "shown" : (base ? "other" : "none"),
        "confirmed", confirmed, "gap", gap)
      done({ ok: false, error: "The last session changed. Nothing was reopened.", field: "changed" })
    }
    function run(args, done) { console.log("PROBE run", args[0]) }
    function sessions(kind, key, done) { done({ ok: true, sessions: test.views.history }) }
    function monthData(key, company, done) { done({ ok: true, month: test.views.month }) }
    function notify(title, body) { console.log("PROBE notify", body) }
  }
  QtObject {
    id: fakeBar
    property var shell: svc
    property color urgent: "red"
    property color barForeground: "white"
    property string fontFamily: "monospace"
    property bool vertical: false
    property int barSize: 30
    property string position: "top"
    property var activePopout: null
    function requestPopout(p) { activePopout = p }
    function releasePopout(p) { activePopout = null }
    function hideTooltip(p) {}
    function showTooltip() {}
  }
  FloatingWindow {
    implicitWidth: 500; implicitHeight: 800; visible: true
    WorklogPanel { id: panel; bar: fakeBar; manageIpc: false }
  }
  property int step: 0
  Timer {
    interval: 300; running: true; repeat: true
    onTriggered: {
      step++
      if (step === 1) { panel.open(); panel.newEntry("2026-11-24") }
      if (step === 2) { panel.probeEditor.setRow(0, "from", 500); panel.probeEditor.probeTags.forceActiveFocus(); panel.close() }
      if (step === 3) { panel.open() }
      if (step === 4) {
        console.log("PROBE new", panel.page, panel.editorMode, "from", panel.probeEditor.rowsArray()[0].from,
          "focus", panel.focusNow === panel.probeEditor.probeTags)
        panel.close(); svc.view = test.views.stopped; svc.requestedPage = "review"; panel.open()
      }
      if (step === 5) { panel.close(); svc.view = test.views.ended }
      if (step === 6) { panel.open() }
      if (step === 7) {
        console.log("PROBE review", panel.page, "rows", panel.probeEditor.rowsArray().length)
        panel.submitEditor(panel.probeEditor.check.segments, "Review", "", false)
      }
      if (step === 8) { panel.close(); svc.view = test.views.saved; panel.open(); panel.editSession(svc.view.recent[0]) }
      if (step === 9) { panel.close(); svc.view = test.views.corrected }
      if (step === 10) { panel.open() }
      if (step === 11) {
        console.log("PROBE edit", panel.page, panel.editorMode, "summary", panel.probeEditor.summaryText)
        panel.submitEditor(panel.probeEditor.check.segments, panel.probeEditor.summaryText, "", false)
        svc.view = test.views.first
        panel.go("track")
      }
      if (step === 12) { panel.askDiscard(); svc.view = test.views.second }
      if (step === 13) { panel.runConfirmed(); console.log("PROBE after", panel.page); svc.view = test.views.endA; panel.go("review") }
      // Elsewhere the reviewed session is confirmed and another one ends:
      // the view goes from ending to ending with no idle view in between.
      if (step === 14) { svc.view = test.views.endB }
      if (step === 15) {
        console.log("PROBE replaced review", panel.page)
        panel.askDestroy(); panel.runConfirmed(); console.log("PROBE after", panel.page)
        // A dialog with no session id sends no discard at all.
        panel.confirmAction = "discard"; panel.discardId = ""; panel.runConfirmed()
      }
      // Each delete dialog (edit form, history row, month row) sends the base
      // of the row it opened on, so a session corrected since is refused.
      if (step === 16) {
        svc.view = test.views.saved; panel.editSession(svc.view.recent[0])
        panel.askDestroy(); panel.runConfirmed()
      }
      if (step === 17) { console.log("PROBE after", panel.page); panel.cursor = 0; panel.askDeleteRow(); panel.runConfirmed() }
      if (step === 18) { console.log("PROBE after", panel.page); panel.openMonth("this", svc.currentCompany) }
      if (step === 19) {
        panel.monthCursor = panel.monthRows.findIndex(function(r) { return r.kind === "session" })
        panel.askDeleteMonthRow(); panel.runConfirmed()
      }
      // The review's autosave and Back carry the reviewed session's id; the
      // fake helper refuses both as if another session replaced it.
      if (step === 20) {
        console.log("PROBE after", panel.page)
        svc.view = test.views.endA; panel.go("review"); panel.probeEditor.addTag("late")
        console.log("PROBE after", panel.page)
      }
      if (step === 21) { panel.go("review"); panel.cancelEditor(); console.log("PROBE after", panel.page) }
      // Typed, then replaced before the 1 s autosave: nothing is sent.
      if (step === 22) {
        panel.go("review"); panel.probeEditor.probeTags.textEdited(); svc.view = test.views.endB
        console.log("PROBE replaced", panel.page)
      }
      if (step === 26) {
        console.log("PROBE quiet")
        // Typed, then the panel closes: the draft goes at once, with the id.
        svc.draftAnswer = "ok"; svc.view = test.views.endA; panel.go("review")
        panel.probeEditor.probeTags.textEdited(); panel.close()
      }
      // The other monitor's panel wrote a newer draft of the same session.
      if (step === 27) { svc.view = test.views.endA2; panel.open() }
      if (step === 28) {
        console.log("PROBE kept", panel.page, "summary", panel.probeEditor.summaryText)
        // Away prompt: refused with nothing left to ask, then Track.
        svc.view = test.views.pausedA; svc.prompt = test.awayPrompt; panel.go("away")
        console.log("PROBE page", panel.page)
        panel.answerAway("count"); console.log("PROBE after", panel.page)
      }
      if (step === 29) {
        // Refused, the service asked again: the page stays on the new prompt.
        svc.awayAnswer = "rebuilt"; svc.prompt = test.awayPrompt; panel.go("away")
        panel.answerAway("resume"); console.log("PROBE after", panel.page)
        // Stay paused: Track and its announce only after the helper agreed.
        svc.awayAnswer = "ok"; svc.logAnnounce = true; panel.answerAway("keep"); console.log("PROBE after", panel.page)
        svc.logAnnounce = false; svc.prompt = test.awayPrompt; panel.go("away"); panel.answerAway("end")
      }
      // Typed in the review, then Esc before the 1 s autosave: the text goes
      // at once with the session's id, and the review shows it when it opens again.
      if (step === 30) {
        svc.prompt = null; svc.draftAnswer = "ok"; svc.view = test.views.endA; panel.go("review")
        panel.probeEditor.probeSummary.text = "Typed before Esc"; panel.probeEditor.probeSummary.textEdited()
        panel.probeCatcher.forceActiveFocus(); panel.pressEscape(); console.log("PROBE escaped", panel.page)
      }
      if (step === 35) {
        panel.go("review"); console.log("PROBE reopened summary", panel.probeEditor.summaryText)
        // Typed, then the same review loads again: the text is sent and kept.
        panel.probeEditor.probeSummary.text = "Typed before a reload"; panel.probeEditor.probeSummary.textEdited()
        panel.go("review"); console.log("PROBE reloaded summary", panel.probeEditor.summaryText)
      }
      if (step === 40) { console.log("PROBE settled summary", panel.probeEditor.summaryText) }
      // Reopen asks first how to count the time since the session ended:
      // each answer sends the record the page opened on, with its gap and the
      // confirmation, even when another record is offered by then; Esc sends
      // nothing; a session that ended under a minute ago reopens at once.
      if (step === 41) {
        svc.view = test.views.reopenNow; panel.go("track")
        svc.nowMs = Date.parse(svc.view.reopenable.end) + 20 * 60000
        console.log("PROBE reopen offered", panel.canReopen, "key", panel.footerKeys.some(function(k) { return k.key === "r" }))
        panel.askReopen(); console.log("PROBE asked", panel.page, panel.probeReopenLine)
        panel.answerReopen("work"); console.log("PROBE after", panel.page)
      }
      if (step === 42) {
        panel.askReopen(); console.log("PROBE asked", panel.page)
        var other = JSON.parse(JSON.stringify(test.views.reopenNow))
        other.reopenable.id = "s_other"; other.reopenable.base = "b_other"
        svc.view = other; panel.answerReopen("pause"); console.log("PROBE after", panel.page)
      }
      if (step === 43) {
        svc.view = test.views.reopenNow; panel.askReopen(); console.log("PROBE asked", panel.page)
        panel.pressEscape(); console.log("PROBE escaped", panel.page)
        panel.answerReopen("work")
      }
      if (step === 44) {
        svc.nowMs = Date.parse(svc.view.reopenable.end) + 30000
        panel.askReopen(); console.log("PROBE under a minute", panel.page)
        svc.nowMs = Date.parse("2026-11-25T12:00:00Z")
      }
      // The continued record is on the live card, not in Recent.
      if (step === 45) {
        svc.view = test.views.continuing
        var cid = svc.view.active.continues.id
        console.log("PROBE recent", svc.view.recent.some(function(r) { return r.id === cid }), panel.probeRecentIds.indexOf(cid) >= 0)
      }
      // The pill and the live card show a continuation with its record's time.
      if (step === 46) { svc.sessionSec = 600; console.log("PROBE pill", panel.pillLabel, "since", panel.shownSince === svc.view.active.continues.start) }
      if (step === 47) { svc.view = test.views.running; console.log("PROBE running offered", panel.canReopen) }
      // Reopened sessions with segments under a minute, through the review.
      if (step === 48) {
        // The fake confirm and update never answered: the form still waits.
        panel.probeEditor.busy = false
        svc.logSegments = true; svc.nowMs = Date.parse("2026-11-25T18:00:00Z")
        svc.view = test.views.joinShort; panel.go("review")
        console.log("PROBE totals", panel.probeEditor.totalsLine); panel.probeEditor.submit()
        panel.go("track")
      }
      if (step === 49) {
        svc.view = test.views.joinMixed; panel.go("review"); panel.probeEditor.busy = false
        console.log("PROBE totals", panel.probeEditor.totalsLine); panel.probeEditor.submit()
        panel.go("track")
      }
      // The record a review continues is edited elsewhere after it loaded:
      // its confirm is refused, and the review opened again shows the edit.
      if (step === 50) {
        svc.logSegments = false; svc.continued = true
        svc.view = test.views.contOld; panel.go("review"); panel.probeEditor.busy = false
        panel.probeEditor.probeSummary.text = "Old text"; panel.probeEditor.submit()
        console.log("PROBE refused", panel.page, panel.probeEditor.error)
        svc.view = test.views.contEdited; panel.pressEscape(); panel.go("review")
        console.log("PROBE opened again", panel.page, "summary", panel.probeEditor.summaryText, "tags", panel.probeEditor.probeTags.text)
        panel.probeEditor.submit()
        // Typed, then loaded again with the edit in the view: the pending
        // text goes out with the base it was typed on and never comes back.
        svc.view = test.views.contOld; panel.go("track"); panel.go("review")
        panel.probeEditor.probeSummary.text = "Old pending"; panel.probeEditor.probeSummary.textEdited()
        svc.view = test.views.contEdited; panel.go("review")
      }
      if (step === 51) {
        console.log("PROBE after", panel.page, "summary", panel.probeEditor.summaryText)
        // The autosave of a review still open is refused: Track, then the edit.
        svc.view = test.views.contOld; panel.go("track"); panel.go("review")
        svc.view = test.views.contEdited; panel.probeEditor.addTag("late")
      }
      if (step === 52) {
        console.log("PROBE after", panel.page); panel.go("review")
        console.log("PROBE opened again", panel.page, "summary", panel.probeEditor.summaryText, "tags", panel.probeEditor.probeTags.text)
        Qt.quit()
      }
    }
  }
}
"""


# The real Service.qml with its helper calls, summons and toasts intercepted:
# run() logs the arguments and answers from the script below.
SERVICE_RUN = """  property var probeAnswer: ({ ok: true })
  // The clock's own reads (a new local day) are left out of the log.
  property bool probeViews: true
  function run(args, done) {
    if (args[0] !== "recover" && args[0] !== "heartbeat" && (args[0] !== "view" || probeViews)) console.log("PROBE run", JSON.stringify(args))
    var r = args[0] === "view" || args[0] === "recover" || args[0] === "heartbeat" ? { ok: true, view: view } : probeAnswer
    if (done) done(r)
  }
"""

SERVICE_SHELL = """import QtQuick
import Quickshell
ShellRoot {
  id: test
  property var views: __VIEWS__
  WorklogService { id: svc }
  function who(p) { return !p ? "none" : (p.id === views.pausedA.active.id ? "A" : (p.id === views.pausedB.active.id ? "B" : "other")) }
  property int step: 0
  Timer {
    interval: 300; running: true; repeat: true
    onTriggered: {
      step++
      if (step === 1) {
        // A's prompt is open; elsewhere A ends and B pauses on idle.
        svc.view = test.views.pausedA; svc.checkReturn()
        var a = svc.prompt
        console.log("PROBE prompt", test.who(a))
        svc.view = test.views.pausedB
        svc.probeAnswer = { ok: false, error: "The pause changed. Nothing was done.", field: "changed" }
        svc.unpause(a, function(r) { console.log("PROBE answered", r.field, "prompt", test.who(svc.prompt)) })
        // B's own prompt goes through; IPC resume stays a one-shot command.
        svc.probeAnswer = { ok: true }
        svc.resume(svc.prompt, null)
        svc.resume()
        // The track page's announce names the pause its view showed.
        svc.announce()
        // A prompt left over from A while B is paused: the clock asks about B.
        svc.prompt = a
        svc.probeViews = false
        // The review's autosave: the session and the draftBase it loaded.
        svc.saveDraft("Text", "a", "s1", null, "b1")
      }
      if (step === 6) { console.log("PROBE tick prompt", test.who(svc.prompt)); Qt.quit() }
    }
  }
}
"""


def service_checks(p, views):
    service = (REPO / "Service.qml").read_text()
    start = service.index("  function run(args, done) {")
    end = service.index("  property double lastBusyToastMs", start)
    service = service[:start] + SERVICE_RUN + service[end:]
    for old, new in (
        ('Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-shell", "shell", "summon", pluginId])',
         'console.log("PROBE summon", page)'),
        ('Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-notification-send", "-g", "\U000f051f", Model.clip(title, 80), Model.clip(body, 300)])',
         'console.log("PROBE notify", body)'),
        ('["timeout", "-k", "2", "4", "omarchy-hyprland-session-locked"]', '["false"]'),
    ):
        assert old in service, old
        service = service.replace(old, new)
    (p / "WorklogService.qml").write_text(service)
    shutil.copy(REPO / "HelperRunner.qml", p / "HelperRunner.qml")
    shutil.copy(REPO / "Model.js", p / "Model.js")
    (p / "shell.qml").write_text(SERVICE_SHELL.replace("__VIEWS__", json.dumps(views)))
    (p / "runtime").mkdir(mode=0o700)
    env = dict(os.environ, HOME=str(p), WORKLOG_DATA_DIR=str(p / "data"), QT_QPA_PLATFORM="offscreen",
               XDG_RUNTIME_DIR=str(p / "runtime"))
    r = subprocess.run(["timeout", "15", "qs", "-p", str(p), "--no-color"], env=env,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return r, [line.split("PROBE ", 1)[1] for line in r.stdout.splitlines() if "PROBE " in line]


# The real Panel.qml on the real Service.qml, helper calls intercepted: each
# answer goes through the service's own handle(), a command can be given a
# helper answer or a failure (a stopped helper, a full queue).
BOTH_RUN = """  property var probeAnswers: ({})
  // Drafts held in the queue, then answered as HelperRunner answers merged
  // drafts: the last one is written and every caller gets its result. Only
  // drafts with the same key merge (tests/helper runs the others).
  property bool probeHold: false
  property var probeHeld: []
  function probeRelease() {
    var held = probeHeld, last = held[held.length - 1].args
    if (held.some(function(h) { return Model.queueKey(h.args) !== Model.queueKey(last) })) console.log("PROBE drafts apart")
    probeHeld = []
    var v = JSON.parse(JSON.stringify(view))
    v.active.draft = { summary: last[last.indexOf("--summary") + 1],
      tags: String(last[last.indexOf("--tags") + 1]).split(",").map(function(t) { return t.trim() }).filter(function(t) { return t }) }
    var r = root.handle(JSON.stringify({ ok: true, view: v }), "", false)
    for (var i = 0; i < held.length; i++) if (held[i].done) held[i].done(r)
  }
  function run(args, done) {
    if (args[0] === "recover" || args[0] === "heartbeat") return
    console.log("PROBE run", JSON.stringify(args))
    if (args[0] === "draft" && probeHold) { probeHeld.push({ args: args, done: done }); return }
    var a = probeAnswers[args[0]]
    var failure = a && a.failure ? a.failure : ""
    var r = root.handle(failure ? "" : JSON.stringify(a ? a : { ok: true, view: view }), failure,
      ["view", "month", "sessions"].indexOf(args[0]) >= 0)
    if (done) done(r)
  }
"""

BOTH_SHELL = """import QtQuick
import Quickshell
ShellRoot {
  id: test
  property var views: __VIEWS__
  WorklogService { id: svc }
  QtObject { id: api; function serviceFor(id) { return svc } }
  QtObject {
    id: fakeBar
    property var shell: api
    property color urgent: "red"
    property color barForeground: "white"
    property string fontFamily: "monospace"
    property bool vertical: false
    property int barSize: 30
    property string position: "top"
    property var activePopout: null
    function requestPopout(p) { activePopout = p }
    function releasePopout(p) { activePopout = null }
    function hideTooltip(p) {}
    function showTooltip() {}
  }
  FloatingWindow {
    implicitWidth: 500; implicitHeight: 800; visible: true
    WorklogPanel { id: panel; bar: fakeBar; manageIpc: false }
  }
  FloatingWindow {
    implicitWidth: 500; implicitHeight: 800; visible: true
    WorklogPanel { id: panelB; bar: fakeBar; manageIpc: false }
  }
  property var shown: null
  function state(what) {
    var p = svc.prompt
    console.log("PROBE", what, "page", panel.page, "prompt", p && p.id === test.shown.id && p.pause === test.shown.pause ? "kept" : (p ? "other" : "none"),
      "announced", svc.announced)
  }
  property int step: 0
  Timer {
    interval: 300; running: true; repeat: true
    onTriggered: {
      step++
      // Count as work refused for an overlap with a saved session.
      if (step === 1) { svc.view = test.views.paused; svc.checkReturn(); test.shown = svc.prompt; panel.open() }
      if (step === 2) {
        svc.probeAnswers = { unpause: test.views.overlap }
        panel.answerAway("count"); test.state("overlap")
      }
      // A helper stopped at its deadline, then a full queue.
      if (step === 3) {
        svc.probeAnswers = { resume: { failure: "helper timed out" } }
        panel.answerAway("resume"); test.state("stopped")
      }
      if (step === 4) {
        svc.probeAnswers = { stop: { failure: "busy: too many changes waiting; try again in a moment" } }
        panel.answerAway("end"); test.state("busy")
      }
      // Refused because the pause ended elsewhere: Track, nothing announced.
      if (step === 5) {
        svc.probeAnswers = { unpause: { ok: false, error: "The pause changed. Nothing was done.", field: "changed" },
          view: { ok: true, view: test.views.running } }
        panel.answerAway("count"); test.state("ended")
      }
      // Two monitors: A's review closes with older text, B's with newer, both
      // drafts wait in the queue and merge; A reopens after it drained.
      if (step === 6) {
        svc.probeAnswers = {}; svc.view = test.views.endA; svc.probeHold = true
        panel.go("review"); panel.probeEditor.probeSummary.text = "A older"; panel.probeEditor.probeSummary.textEdited(); panel.close()
        panelB.open(); panelB.probeEditor.probeSummary.text = "B newer"; panelB.probeEditor.probeSummary.textEdited(); panelB.close()
      }
      if (step === 7) { svc.probeHold = false; svc.probeRelease() }
      if (step === 8) { panel.open(); console.log("PROBE reopened A", panel.page, "summary", panel.probeEditor.summaryText) }
      if (step === 9) {
        // A's own draft, not merged: the marker moves and a reopen keeps the text.
        panel.probeEditor.probeSummary.text = "A after"; panel.probeEditor.probeSummary.textEdited(); panel.close()
      }
      if (step === 10) { panel.open(); console.log("PROBE reopened A", panel.page, "summary", panel.probeEditor.summaryText); Qt.quit() }
    }
  }
}
"""


def both_checks(p, views):
    service = (REPO / "Service.qml").read_text()
    start = service.index("  function run(args, done) {")
    end = service.index("  property double lastBusyToastMs", start)
    service = service[:start] + BOTH_RUN + service[end:]
    for old, new in (
        ('Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-shell", "shell", "summon", pluginId])',
         'console.log("PROBE summon", page)'),
        ('Quickshell.execDetached(["timeout", "-k", "2", "5", "omarchy-notification-send", "-g", "\U000f051f", Model.clip(title, 80), Model.clip(body, 300)])',
         'console.log("PROBE notify", body)'),
        ('["timeout", "-k", "2", "4", "omarchy-hyprland-session-locked"]', '["false"]'),
        # The views are from another day: no re-read for a new local date and
        # no toast for a review waiting since yesterday.
        ("if (root.view && day !== root.view.today.date && !root.helperBusy) root.refresh()", ""),
        ('notify("Hours Worked", "A session is waiting for review")', ""),
    ):
        assert old in service, old
        service = service.replace(old, new)
    (p / "WorklogService.qml").write_text(service)
    (p / "shell.qml").write_text(BOTH_SHELL.replace("__VIEWS__", json.dumps(views)))
    env = dict(os.environ, HOME=str(p), WORKLOG_DATA_DIR=str(p / "data"), QT_QPA_PLATFORM="offscreen",
               XDG_RUNTIME_DIR=str(p / "runtime"))
    r = subprocess.run(["timeout", "20", "qs", "-p", str(p), "--no-color"], env=env,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    return r, [line.split("PROBE ", 1)[1] for line in r.stdout.splitlines() if "PROBE " in line]


def main():
    with tempfile.TemporaryDirectory(prefix="worklog-panel-", dir=os.environ.get("TMPDIR")) as tmp:
        p = pathlib.Path(tmp)
        (p / "runtime").mkdir(mode=0o700)
        env = dict(os.environ, WORKLOG_DATA_DIR=str(p / "data"), WORKLOG_TZ="Europe/Madrid",
                   QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=str(p / "runtime"))

        def helper(at, *args, key="view"):
            env["WORKLOG_NOW"] = "2026-11-25T" + (at if at.count(":") == 2 else at + ":00") + "Z"
            out = subprocess.run([sys.executable, "-I", str(REPO / "worklog.py"), "--stdin"],
                                 input=json.dumps(list(args)), env=env, capture_output=True, text=True, check=True)
            r = json.loads(out.stdout)
            assert r["ok"], r
            return r[key]

        views = {"start": helper("08:00", "view")}
        helper("09:00", "start")
        views["stopped"] = helper("10:00", "stop")
        # Elsewhere, while this panel is closed: back to work and ended again.
        helper("10:01", "back")
        helper("11:00", "resume")
        views["ended"] = helper("12:00", "stop")
        views["saved"] = helper("12:01", "confirm", "--summary", "Original")
        # The history and month pages as their delete dialogs see the saved row.
        views["history"] = helper("12:01", "sessions", "--week", "this", key="sessions")
        views["month"] = helper("12:01", "month", "--month", "this", "--company", views["saved"]["currentCompany"], key="month")
        views["corrected"] = helper("12:02", "update", "--id", views["saved"]["recent"][0]["id"], "--summary", "Corrected elsewhere")
        # A discard dialog opens on the first; elsewhere it ends and another starts.
        views["first"] = helper("12:10", "start")
        helper("12:20", "discard")
        views["second"] = helper("12:30", "start")
        views["endA"] = helper("12:40", "stop")
        helper("12:41", "confirm", "--summary", "A")
        helper("12:50", "start")
        views["endB"] = helper("13:00", "stop")
        views["endA2"] = json.loads(json.dumps(views["endA"]))
        # Two automatic pauses of two sessions, for the away prompt.
        helper("13:01", "discard")
        helper("13:02", "start")
        views["pausedA"] = helper("13:10", "pause", "--reason", "idle")
        helper("13:11", "discard")
        helper("13:20", "start")
        views["pausedB"] = helper("13:30", "pause", "--reason", "idle")
        views["endA2"]["active"]["draft"] = {"summary": "Typed on the other monitor", "tags": []}
        # Count as work for B refused: a session saved since lies in the absence.
        both = {"paused": helper("13:45", "add", "--summary", "Other", "--segments",
                                 json.dumps([{"start": "2026-11-25T13:35:00Z", "end": "2026-11-25T13:40:00Z"}]))}
        pb = both["paused"]["active"]
        env["WORKLOG_NOW"] = "2026-11-25T13:46:00Z"
        out = subprocess.run([sys.executable, "-I", str(REPO / "worklog.py"), "--stdin"], env=env, capture_output=True, text=True,
                             input=json.dumps(["unpause", "--id", pb["id"], "--pause", pb["pause"]]))
        both["overlap"] = json.loads(out.stdout)
        assert not both["overlap"]["ok"] and both["overlap"]["field"] != "changed", both["overlap"]
        views["running"] = helper("13:47", "resume")
        both["running"] = views["running"]
        # Idle again: the last session is offered for reopening, asked past 3 hours.
        helper("13:50", "discard")
        views["reopenNow"] = helper("14:00", "view")
        views["reopenLate"] = helper("17:00", "view")
        assert views["reopenNow"]["reopenable"]["id"] == views["reopenLate"]["reopenable"]["id"]
        assert views["reopenNow"]["reopenable"]["base"] == views["reopenLate"]["reopenable"]["base"]
        assert (views["reopenNow"]["reopenable"]["ask"], views["reopenLate"]["reopenable"]["ask"]) == (False, True)
        # A newer record ended elsewhere, then reopened: 20 minutes on its record.
        helper("17:01", "add", "--summary", "replacement", "--segments", json.dumps([
            {"start": "2026-11-25T16:40:00Z", "end": "2026-11-25T17:00:00Z"}]))
        views["replacement"] = helper("17:02", "view")
        assert views["replacement"]["reopenable"]["id"] != views["reopenNow"]["reopenable"]["id"]
        views["continuing"] = helper("17:05", "reopen")
        assert views["continuing"]["active"]["continues"]["workedSec"] == 1200
        both["endA"] = views["endA"]
        # Reopened again for 40 seconds, then on with 30 s and 10 minutes more.
        helper("17:06", "stop")
        helper("17:06", "confirm")
        helper("17:06:10", "reopen")
        views["joinShort"] = helper("17:06:40", "stop")
        shutil.copytree(p / "data", p / "data-short")
        helper("17:06:50", "back")
        helper("17:10", "resume")
        helper("17:10:30", "pause")
        helper("17:20", "resume")
        views["joinMixed"] = helper("17:30", "stop")
        shutil.copytree(p / "data", p / "data-mixed")

        # That review as loaded, then its record edited elsewhere.
        shutil.copytree(p / "data-short", p / "data-edited")
        env["WORKLOG_DATA_DIR"] = str(p / "data-edited")
        views["contOld"] = helper("17:07", "view")
        views["contEdited"] = helper("17:08", "update", "--id", views["contOld"]["active"]["continues"]["id"],
                                     "--summary", "Edited elsewhere", "--tags", "edited")
        env["WORKLOG_DATA_DIR"] = str(p / "data")

        def stored(name, *args):
            """The record after a confirm on a copy of one of those sessions."""
            data = tempfile.mkdtemp(dir=tmp)
            shutil.copytree(p / ("data-" + name), data, dirs_exist_ok=True)
            env["WORKLOG_DATA_DIR"] = data
            rec = views["joinShort"]["active"]["continues"]["id"]
            helper("18:00", "confirm", *args)
            log = json.loads((pathlib.Path(data) / "worklog.json").read_text())
            return [s for s in log["sessions"] if s["id"] == rec][0]["segments"]

        for f in REPO.glob("*.qml"):
            shutil.copy(f, p / f.name)
        shutil.copy(REPO / "Model.js", p / "Model.js")
        (p / "Commons").symlink_to(SHELL / "Commons")
        (p / "Ui").mkdir()
        for f in (SHELL / "Ui").iterdir():
            if f.name != "KeyboardPanel.qml":
                (p / "Ui" / f.name).symlink_to(f)
        (p / "Ui" / "KeyboardPanel.qml").write_text(KEYBOARD_PANEL)
        panel = (p / "Panel.qml").read_text().replace(
            "  id: root\n", "  id: root\n  property alias probeEditor: editor\n  property alias probeCatcher: keyCatcher\n"
            "  readonly property string probeReopenLine: Model.reopenEndedLine(reopenShown, nowMs)\n"
            "  readonly property var probeRecentIds: trackRecent.map(function(r) { return r.id })\n", 1)
        (p / "WorklogPanel.qml").write_text(panel)
        (p / "Panel.qml").unlink()
        editor = (p / "SessionEditor.qml").read_text()
        i = editor.index("  property string mode:")
        (p / "SessionEditor.qml").write_text(editor[:i] + "  property alias probeTags: tagsField\n  property alias probeSummary: summaryEdit\n" + editor[i:])
        (p / "shell.qml").write_text(SHELL_QML.replace("__VIEWS__", json.dumps(views)))

        r = subprocess.run(["timeout", "30", "qs", "-p", str(p), "--no-color"], env=env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        probe = [line.split("PROBE ", 1)[1] for line in r.stdout.splitlines() if "PROBE " in line]
        want = [
            "new editor new from 500 focus true",
            "review review rows 2",
            "confirm rows 2 base current",
            "edit editor edit summary Original",
            "update base loaded",
            "discard id asked",
            "notify The session changed. Nothing was discarded.",
            "after track",
            "replaced review track",
            "discard id reviewed",
            "notify The session changed. Nothing was discarded.",
            "after track",
            "notify The session changed. Nothing was discarded.",
        ]
        for page in ("history", "history", "month"):
            want += ["delete saved base loaded", "notify The session changed elsewhere. Open it again.", "after " + page]
        want += [
            "draft id reviewed", "notify The session changed. The summary was not saved.", "after track",
            "back id reviewed", "notify The session changed. Nothing was reopened.", "after track",
            "replaced track", "quiet", "draft id reviewed",
            "kept review summary Typed on the other monitor",
            "page away", "unpause prompt shown", "after track",
            "resume prompt shown", "after away", "keep prompt shown", "announce", "after track", "stop prompt shown",
            "draft id reviewed summary Typed before Esc", "escaped track", "reopened summary Typed before Esc",
            "draft id reviewed summary Typed before a reload", "reloaded summary Typed before a reload",
            "settled summary Typed before a reload",
            "reopen offered true key true",
            "asked reopen The session ended at 14:40, 20m ago.",
            "reopen id shown base shown confirmed true gap work", "notify The last session changed. Nothing was reopened.", "after track",
            "asked reopen",
            "reopen id shown base shown confirmed true gap pause", "notify The last session changed. Nothing was reopened.", "after track",
            "asked reopen", "escaped track",
            "reopen id shown base shown confirmed true gap work", "notify The last session changed. Nothing was reopened.",
            "under a minute track",
            "recent true false",
            "pill 0:30 since true",
            "running offered false",
            "totals 0m worked · 0m paused · 18:06 – 18:06",
            "segments " + json.dumps(views["joinShort"]["active"]["segments"], separators=(",", ":")),
            "totals 10m worked · 13m paused · 18:06 – 18:30 · 1 segment under a minute not counted",
            "segments " + json.dumps([views["joinMixed"]["active"]["segments"][i] for i in (0, 2)], separators=(",", ":")),
            "confirm before the edit summary Old text tags  company shown",
            "refused review The session changed elsewhere. Open it again.",
            "opened again review summary Edited elsewhere tags edited",
            "confirm after the edit summary Edited elsewhere tags edited company shown",
            "draft before the edit summary Old pending", "notify The session changed. The summary was not saved.",
            "after review summary Edited elsewhere",
            "draft before the edit summary replacement", "notify The session changed. The summary was not saved.",
            "after track", "opened again review summary Edited elsewhere tags edited",
        ]
        errors = [line for line in r.stdout.splitlines() if "TypeError" in line or "ReferenceError" in line]
        if probe != want or errors or r.returncode != 0:
            print(r.stdout)
            print("got ", probe)
            print("want", want)
            raise SystemExit(1)
        sent = [x.split(" ", 1)[1] for x in probe if x.startswith("segments ")]
        for name, segments, ends in (("short", sent[0], ["17:06:40"]), ("mixed", sent[1], ["17:06:40", "17:30:00"])):
            got = stored(name, "--segments", segments)
            assert got == stored(name), (name, got)
            assert [s["end"][11:19] for s in got] == ends, (name, got)
        print("panel: %d checks passed" % (len(want) + 2))

        svc_dir = p / "service"
        svc_dir.mkdir()
        a, b = views["pausedA"]["active"], views["pausedB"]["active"]
        r, probe = service_checks(svc_dir, {"pausedA": views["pausedA"], "pausedB": views["pausedB"]})
        want = [
            "summon away", "prompt A",
            "run " + json.dumps(["unpause", "--id", a["id"], "--pause", a["pause"]], separators=(",", ":")),
            "notify The pause changed. Nothing was done.",
            'run ["view"]', "summon away", "answered changed prompt B",
            "run " + json.dumps(["resume", "--id", b["id"], "--pause", b["pause"]], separators=(",", ":")),
            'run ["resume"]',
            "run " + json.dumps(["announce", "--id", b["id"], "--pause", b["pause"]], separators=(",", ":")),
            'run ["draft","--id","s1","--base","b1","--summary","Text","--tags","a"]',
            "summon away", "tick prompt B",
        ]
        errors = [line for line in r.stdout.splitlines() if "TypeError" in line or "ReferenceError" in line]
        if probe != want or errors or r.returncode != 0:
            print(r.stdout)
            print("got ", probe)
            print("want", want)
            raise SystemExit(1)
        print("service: %d checks passed" % len(want))

        both_dir = p / "both"
        shutil.copytree(p, both_dir, symlinks=True, ignore=shutil.ignore_patterns("service", "both", "data", "runtime", "shell.qml"))
        (both_dir / "runtime").mkdir(mode=0o700)
        r, probe = both_checks(both_dir, both)
        unpause = "run " + json.dumps(["unpause", "--id", pb["id"], "--pause", pb["pause"]], separators=(",", ":"))
        want = [
            "summon away",
            unpause, "notify " + both["overlap"]["error"], 'run ["view"]', "overlap page away prompt kept announced false",
            "run " + json.dumps(["resume", "--id", pb["id"], "--pause", pb["pause"]], separators=(",", ":")),
            "notify helper timed out; the change may have been saved, check before trying again",
            'run ["view"]', "stopped page away prompt kept announced false", 'run ["view"]',
            "run " + json.dumps(["stop", "--id", pb["id"], "--pause", pb["pause"]], separators=(",", ":")),
            'run ["view"]', "busy page away prompt kept announced false",
            unpause, "notify The pause changed. Nothing was done.", 'run ["view"]', "ended page track prompt none announced true",
        ]
        draft = lambda text: "run " + json.dumps(["draft", "--id", both["endA"]["active"]["id"], "--summary", text, "--tags", ""], separators=(",", ":"))
        want += [draft("A older"), draft("B newer"), "reopened A review summary B newer",
                 draft("A after"), "reopened A review summary A after"]
        errors = [line for line in r.stdout.splitlines() if "TypeError" in line or "ReferenceError" in line]
        if probe != want or errors or r.returncode != 0:
            print(r.stdout)
            print("got ", probe)
            print("want", want)
            raise SystemExit(1)
        print("panel and service: %d checks passed" % len(want))


main()
