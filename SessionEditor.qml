import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The session form: what was done, tags, the work segments and their totals,
// then the buttons. Four uses:
//   review  the end-of-session page (Confirm, Back to work, Discard)
//   edit    a confirmed session from the history (Save, Cancel, Delete)
//   live    the running or paused session (Save, Cancel); it stays as it is:
//           a running last segment stays open, the summary can wait
//   new     time that was not tracked (Add, Cancel); the last segment can run
//           on until now ("now"), which starts a timer with the earlier
//           segments already in it
//
// Rows live in a ListModel so typing in a time field never rebuilds the row
// under the cursor; `revision` ticks on every edit and drives the live check
// (Model.checkRows, the same rules worklog.py applies on save).
Item {
  id: editor

  property string mode: "review"
  property color foreground: Commons.Color.popups.text
  property color accent: Commons.Color.accent
  property color urgent: Commons.Color.urgent
  property string fontFamily: Style.font.family
  property var suggestions: []
  property double nowMs: Date.now()
  property bool busy: false
  property string error: ""
  property string errorField: ""
  // Day the rows of a new entry fall on; the ‹ › buttons move it.
  property string dateKey: Model.localDateKey(Date.now())
  // Companies ({ id, name, tag, archived }) and the one this session belongs
  // to. The chips show with two or more active companies, or when the
  // session's own company is archived.
  property var companies: []
  property string company: ""
  readonly property var companyChoices: companies.filter(function(c) { return !c.archived || c.id === editor.company })
  // The cycle that bills the session; "" is the cycle of its dates.
  property string billIn: ""
  // The switch that shows the cycle chips; off bills the session in the cycle of its dates.
  property bool billOther: false
  readonly property int cycleDay: {
    for (var i = 0; i < companies.length; i++) if (companies[i].id === company) return companies[i].cycleDay
    return 1
  }
  readonly property bool showBillIn: mode !== "live" && !runsOn
  readonly property var billChoices: { revision; return Model.billChoices(cycleDay, rowModel.count ? rowModel.get(0).date : dateKey, billIn) }
  readonly property bool showCompanies: companies.filter(function(c) { return !c.archived }).length > 1
    || companies.some(function(c) { return c.archived && c.id === editor.company })

  readonly property color dim: Util.alpha(foreground, 0.72)
  readonly property color hoverFill: Style.hoverFillFor(foreground, accent)
  // Only with no session live: the running segment becomes the timer.
  property bool canRunOn: true
  // The state a live session was in when the form opened ("running", "paused").
  property string liveState: ""
  // The end of the record a reopened session adds to; a first segment that
  // starts there is counted whatever its length.
  property string joinEnd: ""
  readonly property bool mustRunOn: mode === "live" && liveState === "running"
  readonly property bool allowOpen: (mode === "new" && canRunOn) || mustRunOn

  property int revision: 0
  readonly property var check: { revision; nowMs; return Model.checkRows(rowsArray(), nowMs, allowOpen, mode === "live" ? liveState : "", joinEnd) }
  readonly property bool runsOn: { revision; return rowModel.count > 0 && rowModel.get(rowModel.count - 1).open === true }
  // Totals, live. A start on another day than the page's (a start ahead of
  // now moved to the day before) names that day.
  readonly property string totalsLine: {
    if (check.error) return ""
    var firstDay = Model.localDateKey(Model.parseIso(check.first))
    var pageDay = rowModel.count > 0 ? rowModel.get(0).date : firstDay
    return Model.fmtDuration(check.workedSec) + " worked · "
      + Model.fmtDuration(check.pausedSec) + " paused · "
      + (firstDay !== pageDay ? Model.dayLabel(firstDay) + " " : "")
      + Model.localHM(check.first) + " – " + (check.last ? Model.localHM(check.last) : "now")
      + (check.dropped ? " · " + Model.droppedLine(check.dropped) : "")
  }
  readonly property string summaryText: summaryEdit.text
  readonly property string tagsText: tagsField.text

  signal submitted(var segments, string summary, string tags, bool running)
  signal cancelled()
  signal destroyRequested()
  signal draftEdited(string summary, string tags)
  signal escapePressed()

  ListModel { id: rowModel }

  function rowsArray() {
    var out = []
    for (var i = 0; i < rowModel.count; i++) {
      var r = rowModel.get(i)
      out.push({ date: r.date, from: r.from, to: r.to, open: r.open, endReason: r.endReason, startIso: r.startIso, endIso: r.endIso })
    }
    return out
  }

  function load(rows, summary, tags, companyId, billed, recordEnd) {
    if (companyId !== undefined) company = companyId
    billIn = billed || ""
    billOther = billIn !== ""
    joinEnd = recordEnd || ""
    rowModel.clear()
    for (var i = 0; i < rows.length; i++)
      rowModel.append({ date: rows[i].date, from: rows[i].from, to: rows[i].to, open: !!rows[i].open, endReason: rows[i].endReason || "",
        startIso: rows[i].startIso || "", endIso: rows[i].endIso || "" })
    if (rows.length) dateKey = rows[0].date
    summaryEdit.text = summary || ""
    tagsField.text = (tags || []).join(", ")
    draftTimer.stop()
    error = ""
    errorField = ""
    revision++
  }

  // The review's pending autosave: sent at once when the review is left, the
  // panel closes or the review goes back to work; dropped when its session
  // was replaced, confirmed or discarded. flushDraft returns what it sent.
  function cancelDraft() { draftTimer.stop() }
  function flushDraft() {
    if (!draftTimer.running) return null
    draftTimer.stop()
    if (mode !== "review") return null
    var sent = { summary: summaryEdit.text, tags: tagsField.text }
    draftEdited(sent.summary, sent.tags)
    return sent
  }
  // A draft written by another panel since this review loaded, or the text
  // this review sent before loading again. tags: a list or the field's text.
  function loadDraft(summary, tags) {
    draftTimer.stop()
    summaryEdit.text = summary || ""
    tagsField.text = Array.isArray(tags) ? tags.join(", ") : String(tags || "")
  }

  // A new entry: today one segment ending now, an hour long; another day
  // 09:00 to 10:00 on that day.
  function loadNew(day, companyId) {
    var now = new Date()
    var today = Model.localDateKey(now.getTime())
    var key = day || today
    if (key >= today) {
      var to = now.getHours() * 60 + now.getMinutes()
      load([{ date: today, from: Math.max(0, to - 60), to: to, open: false }], "", [], companyId)
    } else {
      load([{ date: key, from: 540, to: 600, open: false }], "", [], companyId)
    }
  }

  // Delayed: the panel's own focus prime lands on its key catcher first.
  function focusSummary() { focusTimer.restart() }
  Timer {
    id: focusTimer
    interval: 120
    onTriggered: summaryEdit.forceActiveFocus()
  }

  function setRow(i, key, value) {
    rowModel.setProperty(i, key, value)
    if (key === "to") rowModel.setProperty(i, "endReason", "edited")
    revision++
  }

  function addRow() {
    var last = rowModel.count ? rowModel.get(rowModel.count - 1) : null
    // The running segment stays last: the new one goes before it.
    if (mustRunOn && last && last.open) {
      var before = rowModel.count > 1 ? rowModel.get(rowModel.count - 2) : null
      var from = before && before.date === last.date ? Math.min(last.from, Model.rowNextMinute(before)) : Math.max(0, last.from - 60)
      rowModel.insert(rowModel.count - 1, { date: last.date, from: from, to: last.from, open: false, endReason: "edited", startIso: "", endIso: "" })
      revision++
      return
    }
    var start = last ? (last.open ? Math.min(1439, minutesNow()) : Model.rowNextMinute(last)) : Math.max(0, minutesNow() - 60)
    if (last && last.open) {
      rowModel.setProperty(rowModel.count - 1, "open", false)
      rowModel.setProperty(rowModel.count - 1, "to", start)
    }
    rowModel.append({ date: last ? last.date : dateKey, from: start, to: Math.min(1439, minutesNow()), open: false, endReason: "edited", startIso: "", endIso: "" })
    revision++
  }

  function removeRow(i) {
    if (rowModel.count <= 1 || (mustRunOn && rowModel.get(i).open)) return
    rowModel.remove(i)
    revision++
  }

  function shiftDate(days) {
    dateKey = Model.addDays(dateKey, days)
    for (var i = 0; i < rowModel.count; i++) rowModel.setProperty(i, "date", dateKey)
    revision++
  }

  function minutesNow() {
    var d = new Date(nowMs)
    return d.getHours() * 60 + d.getMinutes()
  }


  function submit() {
    if (busy) return
    if (check.error) { error = check.error; errorField = "segments"; return }
    // A session that goes on gets its summary at the review.
    if (summaryEdit.text.trim() === "" && !runsOn && mode !== "live") { error = "Write what you did"; errorField = "summary"; summaryEdit.forceActiveFocus(); return }
    error = ""
    submitted(check.segments, summaryEdit.text.trim(), tagsField.text, runsOn)
  }

  function addTag(tag) {
    var tags = Model.parseTags(tagsField.text)
    if (tags.indexOf(tag) === -1) tags.push(tag)
    tagsField.text = tags.join(", ")
    draftEdited(summaryEdit.text, tagsField.text)
  }

  // Shared key handling for every field: Ctrl+Enter submits, Esc leaves the
  // form, Tab walks the fields (plain Tab would otherwise reach the panel).
  function fieldKey(item, event) {
    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
      submit()
      event.accepted = true
    } else if (event.key === Qt.Key_Escape) {
      escapePressed()
      event.accepted = true
    } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      var next = item.nextItemInFocusChain((event.modifiers & Qt.ShiftModifier) === 0 && event.key === Qt.Key_Tab)
      if (next) next.forceActiveFocus()
      event.accepted = true
    }
  }

  implicitHeight: layout.implicitHeight

  component Caption: Text {
    textFormat: Text.PlainText
    color: editor.dim
    font.family: editor.fontFamily
    font.pixelSize: Style.font.caption
  }

  component Chip: Rectangle {
    id: chip
    property string label: ""
    property bool on: false
    property bool warn: false
    property bool clickable: false
    // Long labels (company names) are cut; the tooltip has them whole.
    property real maxWidth: Style.space(160)
    signal clicked()
    implicitWidth: Math.min(chipText.implicitWidth, maxWidth) + Style.space(12)
    implicitHeight: chipText.implicitHeight + Style.space(6)
    radius: Math.min(Style.cornerRadius, height / 2)
    color: on ? Style.selectedAccentFill : "transparent"
    border.width: 1
    border.color: warn ? editor.urgent : (on ? editor.accent : Util.alpha(editor.foreground, 0.28))

    Text {
      id: chipText
      anchors.centerIn: parent
      width: Math.min(implicitWidth, chip.maxWidth)
      text: chip.label
      textFormat: Text.PlainText
      color: chip.warn ? editor.urgent : (chip.on ? editor.accent : (chipMouse.containsMouse ? editor.foreground : editor.dim))
      font.family: editor.fontFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }

    MouseArea {
      id: chipMouse
      anchors.fill: parent
      enabled: chip.clickable
      hoverEnabled: true
      cursorShape: chip.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: chip.clicked()
    }

    PanelToolTip {
      visible: chipMouse.containsMouse && chipText.truncated
      text: chip.label
      fontFamily: editor.fontFamily
    }
  }

  Column {
    id: layout
    width: parent.width
    spacing: Style.space(12)

    Rectangle {
      width: parent.width
      height: form.implicitHeight + Style.space(24)
      radius: Style.cornerRadius
      color: Style.normalFillFor(editor.foreground, editor.accent)

      Column {
        id: form
        x: Style.space(12)
        y: Style.space(12)
        width: parent.width - Style.space(24)
        spacing: Style.space(6)

        Caption { text: "What did you do?" }

        // Multi-line summary: a KeyField (no editable Qt text control).
        KeyField {
          id: summaryEdit
          width: parent.width
          multiline: true
          minHeight: Style.space(72)
          maxHeight: Style.space(160)
          maximumLength: 2000
          radius: Style.cornerRadius
          foreground: editor.foreground
          accent: editor.accent
          urgent: editor.urgent
          invalid: editor.errorField === "summary"
          font.family: editor.fontFamily
          font.pixelSize: Style.font.body
          placeholderText: editor.mode === "live" ? "Optional until the session ends. Ctrl+Enter saves" : "Ctrl+Enter saves"
          onTextEdited: {
            if (editor.errorField === "summary") {
              editor.error = ""
              editor.errorField = ""
            }
            draftTimer.restart()
          }
          onUnhandledKey: function(event) { editor.fieldKey(summaryEdit, event) }
        }

        Item { width: 1; height: Style.space(2); visible: editor.showCompanies }
        Caption { text: "Company"; visible: editor.showCompanies }

        Flow {
          width: parent.width
          spacing: Style.space(6)
          visible: editor.showCompanies

          Repeater {
            model: editor.companyChoices
            delegate: Chip {
              required property var modelData
              label: modelData.name
              on: modelData.id === editor.company
              opacity: modelData.archived ? 0.6 : 1
              clickable: true
              onClicked: editor.company = modelData.id
            }
          }
        }

        Item { width: 1; height: Style.space(2); visible: editor.showBillIn }

        Item {
          width: parent.width
          height: billSwitch.implicitHeight
          visible: editor.showBillIn

          Caption {
            anchors.left: parent.left
            anchors.right: billSwitch.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Bill in a different cycle"
            elide: Text.ElideRight
          }

          AccentSwitch {
            id: billSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: editor.billOther
            foreground: editor.foreground
            accent: editor.accent
            onToggled: {
              editor.billOther = !editor.billOther
              if (!editor.billOther) editor.billIn = ""
            }
          }
        }

        Flow {
          width: parent.width
          spacing: Style.space(6)
          visible: editor.showBillIn && editor.billOther

          Repeater {
            model: editor.billChoices
            delegate: Chip {
              required property var modelData
              label: modelData.label
              on: modelData.on
              clickable: true
              maxWidth: Style.space(200)
              onClicked: editor.billIn = modelData.value
            }
          }
        }

        Item { width: 1; height: Style.space(2) }
        Caption { text: "Tags" }

        KeyField {
          id: tagsField
          width: parent.width
          radius: Style.cornerRadius
          foreground: editor.foreground
          accent: editor.accent
          font.family: editor.fontFamily
          font.pixelSize: Style.font.body
          placeholderText: "comma separated"
          maximumLength: 340
          onTextEdited: draftTimer.restart()
          onUnhandledKey: function(event) { editor.fieldKey(tagsField, event) }
        }

        Flow {
          width: parent.width
          spacing: Style.space(6)
          visible: suggestionRepeater.count > 0

          Repeater {
            id: suggestionRepeater
            model: {
              var have = Model.parseTags(tagsField.text)
              return editor.suggestions.filter(function(t) { return have.indexOf(t) === -1 }).slice(0, 8)
            }
            delegate: Chip {
              required property string modelData
              label: "+ " + modelData
              clickable: true
              onClicked: editor.addTag(modelData)
            }
          }
        }
      }
    }

    // Segments.
    Column {
      width: parent.width
      spacing: Style.space(6)

      RowLayout {
        width: parent.width
        spacing: Style.space(6)

        PanelSectionHeader {
          Layout.fillWidth: true
          text: "Time"
          foreground: editor.foreground
          fontFamily: editor.fontFamily
        }

        // The day an edited or reviewed session starts on.
        Text {
          visible: editor.mode !== "new" && rowModel.count > 0
          text: { editor.revision; return rowModel.count > 0 ? Model.dayLabel(rowModel.get(0).date) : "" }
          textFormat: Text.PlainText
          color: editor.foreground
          font.family: editor.fontFamily
          font.pixelSize: Style.font.body
        }

        // The day of a new entry.
        PanelActionButton {
          visible: editor.mode === "new"
          iconText: "󰅁"
          tooltipText: "Day before"
          foreground: editor.dim
          hoverColor: editor.foreground
          fontFamily: editor.fontFamily
          onClicked: editor.shiftDate(-1)
        }
        Text {
          visible: editor.mode === "new"
          text: editor.dateKey === Model.localDateKey(editor.nowMs) ? "Today, " + Model.dayLabel(editor.dateKey) : Model.dayLabel(editor.dateKey)
          textFormat: Text.PlainText
          color: editor.foreground
          font.family: editor.fontFamily
          font.pixelSize: Style.font.body
        }
        PanelActionButton {
          visible: editor.mode === "new"
          enabled: editor.dateKey < Model.localDateKey(editor.nowMs)
          opacity: enabled ? 1 : 0.35
          iconText: "󰅂"
          tooltipText: "Day after"
          foreground: editor.dim
          hoverColor: editor.foreground
          fontFamily: editor.fontFamily
          onClicked: editor.shiftDate(1)
        }
      }

      Rectangle {
        width: parent.width
        height: segmentRows.implicitHeight
        radius: Style.cornerRadius
        color: Style.normalFillFor(editor.foreground, editor.accent)

        Column {
          id: segmentRows
          width: parent.width

          Repeater {
            model: rowModel
            delegate: Rectangle {
              id: segRow
              required property int index
              required property string date
              required property int from
              required property int to
              required property bool open
              required property string endReason
              required property string startIso
              required property string endIso
              readonly property bool isLast: index === rowModel.count - 1
              readonly property bool flagged: editor.check.error !== "" && editor.check.row === index
              // Days after its start day the segment ends (past midnight: 1).
              readonly property int endDays: { editor.revision; return Model.rowEndDays({ date: date, from: from, to: to, open: open, endIso: endIso }) }
              // A start ahead of now on today began the day before: the row says so.
              readonly property string startDay: {
                editor.revision
                var d = Model.rowStartDate({ date: date, from: from, to: to, open: open, startIso: startIso }, editor.nowMs)
                return d !== date ? "started " + Model.dayLabel(d) : ""
              }
              // A later row on another day than the first says which.
              readonly property string otherDay: { editor.revision; return index > 0 && date !== rowModel.get(0).date ? Model.dayLabel(date) : "" }
              readonly property int seconds: {
                editor.revision
                var c = Model.checkRows([{ date: date, from: from, to: to, open: open, startIso: startIso, endIso: endIso }], editor.nowMs, true, "paused")
                return c.error ? 0 : c.workedSec
              }
              width: segmentRows.width
              height: Style.space(44)
              radius: Style.cornerRadius
              color: rowHover.hovered ? editor.hoverFill : "transparent"

              HoverHandler { id: rowHover }

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(6)
                spacing: Style.space(6)

                Rectangle {
                  Layout.preferredWidth: Style.space(30)
                  Layout.preferredHeight: Style.space(30)
                  radius: Style.cornerRadius
                  color: segRow.open ? Style.selectedAccentFill : Style.normalFillFor(editor.foreground, editor.accent)

                  Text {
                    anchors.centerIn: parent
                    text: segRow.flagged ? "󰀦" : (segRow.open ? "󰐊" : "󰔟")
                    color: segRow.flagged ? editor.urgent : (segRow.open ? editor.accent : editor.dim)
                    font.family: editor.fontFamily
                    font.pixelSize: Style.font.icon
                  }
                }

                TimeField {
                  id: fromField
                  Layout.preferredWidth: Style.space(62)
                  foreground: editor.foreground
                  accent: editor.accent
                  font.family: editor.fontFamily
                  font.pixelSize: Style.font.body
                  minutes: segRow.from
                  onMinutesEdited: function(m) { editor.setRow(segRow.index, "from", m) }
                  radius: Style.cornerRadius
                  onUnhandledKey: function(event) { editor.fieldKey(fromField, event) }
                }

                Text {
                  text: "–"
                  color: editor.dim
                  font.family: editor.fontFamily
                  font.pixelSize: Style.font.body
                }

                TimeField {
                  id: toField
                  visible: !segRow.open
                  Layout.preferredWidth: Style.space(62)
                  foreground: editor.foreground
                  accent: editor.accent
                  font.family: editor.fontFamily
                  font.pixelSize: Style.font.body
                  minutes: segRow.to
                  onMinutesEdited: function(m) { editor.setRow(segRow.index, "to", m) }
                  radius: Style.cornerRadius
                  onUnhandledKey: function(event) { editor.fieldKey(toField, event) }
                }

                Text {
                  visible: segRow.endDays > 0
                  text: "+" + segRow.endDays + (segRow.endDays === 1 ? " day" : " days")
                  textFormat: Text.PlainText
                  color: editor.dim
                  font.family: editor.fontFamily
                  font.pixelSize: Style.font.caption
                }

                // A new entry's last segment can run on: "now".
                Chip {
                  visible: editor.allowOpen && segRow.isLast
                  label: "now"
                  on: segRow.open
                  clickable: editor.mode === "new"
                  onClicked: {
                    var opening = !segRow.open
                    editor.setRow(segRow.index, "open", opening)
                    if (!opening && segRow.to < 0) editor.setRow(segRow.index, "to", editor.minutesNow())
                  }

                  HoverHandler { id: nowHover }
                  PanelToolTip {
                    visible: nowHover.hovered
                    text: editor.mustRunOn ? "Running: Pause or End closes this segment"
                      : (segRow.open ? "Still working: Add starts the timer from here" : "Still working on it: keep this segment running")
                    fontFamily: editor.fontFamily
                  }
                }

                Text {
                  Layout.fillWidth: true
                  Layout.minimumWidth: 0
                  horizontalAlignment: Text.AlignRight
                  // The hours, why the segment ended when it paused on its own
                  // (lock, idle...), and the day of a later row on another day.
                  // Narrow rows lose the end first: the day, then the reason.
                  text: (segRow.seconds >= 60 || segRow.open ? Model.fmtDuration(segRow.seconds)
                    : (editor.check.joined === segRow.index ? segRow.seconds + "s" : "not counted"))
                    + (segRow.endReason !== "" && segRow.endReason !== "edited" && segRow.endReason !== "stop" && !segRow.open ? " · " + segRow.endReason : "")
                    + (segRow.startDay !== "" ? " · " + segRow.startDay : "")
                    + (segRow.otherDay !== "" ? " · " + segRow.otherDay : "")
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: editor.dim
                  font.family: editor.fontFamily
                  font.pixelSize: Style.font.caption
                }

                // Kept in place with one row too, so the columns line up.
                PanelActionButton {
                  enabled: rowModel.count > 1 && !(editor.mustRunOn && segRow.open)
                  opacity: enabled ? 1 : 0
                  iconText: "󰆴"
                  tooltipText: "Remove this segment"
                  foreground: editor.dim
                  hoverColor: editor.urgent
                  fontFamily: editor.fontFamily
                  onClicked: editor.removeRow(segRow.index)
                }
              }
            }
          }

          // Add a segment.
          Rectangle {
            width: segmentRows.width
            height: Style.space(36)
            radius: Style.cornerRadius
            color: addMouse.containsMouse ? editor.hoverFill : "transparent"

            MouseArea {
              id: addMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: editor.addRow()
            }

            Text {
              anchors.verticalCenter: parent.verticalCenter
              x: Style.space(12)
              text: "+  Add segment"
              textFormat: Text.PlainText
              color: addMouse.containsMouse ? editor.foreground : editor.dim
              font.family: editor.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      // This line wraps, so it shows at any width.
      Text {
        width: parent.width
        horizontalAlignment: Text.AlignRight
        wrapMode: Text.WordWrap
        text: editor.totalsLine
        textFormat: Text.PlainText
        color: editor.dim
        font.family: editor.fontFamily
        font.pixelSize: Style.font.caption
      }
    }

    Text {
      width: parent.width
      visible: text !== ""
      text: editor.error !== "" ? editor.error : editor.check.error
      textFormat: Text.PlainText
      wrapMode: Text.WordWrap
      color: editor.urgent
      font.family: editor.fontFamily
      font.pixelSize: Style.font.caption
    }

    RowLayout {
      width: parent.width
      spacing: Style.space(8)

      Button {
        text: editor.mode === "review" ? "Confirm" : (editor.mode === "new" ? (editor.runsOn ? "Add and keep running" : "Add") : "Save")
        iconText: "󰄬"
        active: true
        bordered: true
        foreground: editor.accent
        accent: editor.accent
        fontFamily: editor.fontFamily
        tooltipText: "Ctrl+Enter"
        onClicked: editor.submit()
      }

      Button {
        text: editor.mode === "review" ? "Back to work" : "Cancel"
        foreground: editor.foreground
        accent: editor.accent
        fontFamily: editor.fontFamily
        onClicked: editor.cancelled()
      }

      Item { Layout.fillWidth: true }

      Button {
        id: destroyButton
        visible: editor.mode === "review" || editor.mode === "edit"
        text: editor.mode === "review" ? "Discard" : "Delete"
        foreground: hot ? editor.urgent : editor.dim
        accent: editor.urgent
        fontFamily: editor.fontFamily
        onClicked: editor.destroyRequested()
      }
    }
  }

  // The review page keeps its draft in active.json, 1 s after the last edit.
  Timer {
    id: draftTimer
    interval: 1000
    onTriggered: if (editor.mode === "review") editor.draftEdited(summaryEdit.text, tagsField.text)
  }
}
