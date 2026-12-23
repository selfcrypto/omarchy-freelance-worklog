// Model.js: TZ=Europe/Madrid node --test tests/
process.env.TZ = "Europe/Madrid"
const test = require("node:test")
const assert = require("node:assert")
const M = require("../Model.js")

test("queue keys: drafts merge only on the same session and base", () => {
  const draft = (id, base, text) => ["draft"].concat(id ? ["--id", id] : [], base ? ["--base", base] : [], ["--summary", text, "--tags", ""])
  assert.equal(M.queueKey(draft("s1", "b1", "a")), M.queueKey(draft("s1", "b1", "--summary")))
  const keys = [draft("s1", "b1", "a"), draft("s1", "b2", "a"), draft("s2", "b1", "a"), draft("s1", "", "a"), draft("", "", "a")].map(M.queueKey)
  assert.equal(new Set(keys).size, 5)
  assert.ok(keys.every((k) => k.indexOf("draft") === 0))
  assert.deepEqual([["view"], ["heartbeat", "--at", "x"], ["confirm"], ["update", "--id", "s1"]].map(M.queueKey), ["view", "heartbeat", "", ""])
})

const NOW = Date.parse("2026-10-27T17:30:00Z") // Tue 18:30 Madrid

function pkg(from, to, days, hours, fee, worked, cycleDays) {
  var n = cycleDays || days
  return { from: from, to: to, days: days, billing: "package", monthlyHours: hours, monthlyFee: fee, vatPercent: 21,
    standardRate: 50, currency: "€", owedSec: Math.round(hours * 3600 * days / n / 60) * 60,
    fee: Math.round(fee * days / n * 100) / 100, workedSec: worked }
}

function view(over) {
  return Object.assign({
    state: "running",
    active: { closedSec: 5 * 3600, pausedSec: 3600, openStart: "2026-10-27T16:00:00Z", lastEnd: "2026-10-27T15:00:00Z" },
    today: { date: "2026-10-27", startAt: "2026-10-26T23:00:00Z", workedSec: 5 * 3600 },
    week: {
      startAt: "2026-10-25T23:00:00Z", workedSec: 6 * 3600, targetSec: 10 * 3600, daysLeft: 6,
      days: [
        { date: "2026-10-26", workedSec: 3600 }, { date: "2026-10-27", workedSec: 5 * 3600 },
        { date: "2026-10-28", workedSec: 0 }, { date: "2026-10-29", workedSec: 0 },
        { date: "2026-10-30", workedSec: 0 }, { date: "2026-10-31", workedSec: 0 }, { date: "2026-11-01", workedSec: 0 }
      ]
    },
    month: { startAt: "2026-09-30T22:00:00Z", workedSec: 20 * 3600, targetSec: 40 * 3600, days: 31, elapsedDays: 27, daysLeft: 5,
      expectedSec: Math.round(40 * 3600 * 27 / 31), billing: "package", standardRate: 50, currency: "€", livePart: 0,
      parts: [pkg("2026-10-01", "2026-10-31", 31, 40, 1600, 20 * 3600)] },
    trend: [
      { key: "2026-W43", start: "2026-10-19", workedSec: 13 * 3600, targetSec: 10 * 3600 },
      { key: "2026-W44", start: "2026-10-26", workedSec: 6 * 3600, targetSec: 10 * 3600 }
    ]
  }, over || {})
}

test("durations and clocks", () => {
  assert.strictEqual(M.fmtDuration(0), "0m")
  assert.strictEqual(M.fmtDuration(47 * 60), "47m")
  assert.strictEqual(M.fmtDuration(4 * 3600 + 12 * 60), "4h 12m")
  assert.strictEqual(M.fmtDuration(12 * 3600), "12h")
  assert.strictEqual(M.fmtDuration(-90 * 60), "-1h 30m")
  assert.strictEqual(M.fmtClock(83 * 60 + 59), "1:23")
  assert.strictEqual(M.fmtClock(7 * 60), "0:07")
})

test("money in Spanish format", () => {
  assert.strictEqual(M.fmtMoney(1600, "€"), "1.600 €")
  assert.strictEqual(M.fmtMoney(42.5, "€"), "42,50 €")
  assert.strictEqual(M.fmtMoney(2000, "€", 2), "2.000,00 €")
  assert.strictEqual(M.fmtMoney(null, "€"), "–")
  assert.strictEqual(M.fmtPercent(20.5), "20,5 %")
})

test("live totals add the open segment", () => {
  const v = view()
  assert.strictEqual(M.openSec(v, NOW, null), 1.5 * 3600)
  assert.strictEqual(M.sessionWorkedSec(v, NOW), 6.5 * 3600)
  const w = M.weekLive(v, NOW)
  assert.strictEqual(w.workedSec, 7.5 * 3600)
  assert.strictEqual(w.remainingSec, 2.5 * 3600)
  assert.strictEqual(w.perDaySec, 1500)
  assert.strictEqual(M.weekLine(w), "7h 30m of 10h · 2h 30m left · 6 days left · 25m a day")
  assert.strictEqual(M.openSec(view({ state: "paused" }), NOW, null), 0)
})

test("the week guide gives way to the cycle's lead", () => {
  const ahead = (worked) => view({ month: Object.assign({}, view().month, { workedSec: worked }) })
  // 43h 30m of 40h owed with 5 days left: nothing more this week.
  const covered = M.weekLive(ahead(42 * 3600), NOW)
  assert.deepStrictEqual([covered.paced, covered.remainingSec], [true, 0])
  assert.strictEqual(M.weekGuideLine(covered), "This week 7h 30m, nothing more needed to keep pace")
  assert.strictEqual(M.weekLine(covered), "7h 30m this week · nothing more needed to keep pace")
  // 4h 40m ahead: the pace to Sunday (4 days of this cycle, 1 of the next) less the lead.
  const part = M.weekLive(ahead(38 * 3600), NOW)
  assert.deepStrictEqual([part.paced, part.remainingSec], [true, 6446])
  assert.strictEqual(M.weekGuideLine(part), "This week 7h 30m, 1h 47m more keeps the cycle on pace")
  // Behind pace: the guide's own hours.
  const behind = M.weekLive(view(), NOW)
  assert.deepStrictEqual([behind.paced, behind.remainingSec], [false, 2.5 * 3600])
  // Hourly cycles owe no hours: the guide stands.
  const hourly = M.weekLive(view({ month: Object.assign({}, view().month, { billing: "hourly", targetSec: 0, expectedSec: 0, workedSec: 50 * 3600 }) }), NOW)
  assert.strictEqual(hourly.paced, false)
})

test("open segment is clipped to the period start", () => {
  const v = view({ active: { closedSec: 0, pausedSec: 0, openStart: "2026-10-26T22:00:00Z" } })
  assert.strictEqual(M.openSec(v, NOW, v.today.startAt), Math.floor((NOW - Date.parse("2026-10-26T23:00:00Z")) / 1000))
})

test("month pace and money", () => {
  const m = M.monthLive(view(), NOW)
  assert.strictEqual(m.workedSec, 21.5 * 3600)
  assert.strictEqual(m.expectedSec, Math.round(40 * 3600 * 27 / 31))
  assert.ok(m.balanceSec < 0)
  assert.match(M.paceLine(m), / behind pace$/)
  // Projected on the 40 h owed: 40 h at 50 is 2.000, the package 1.600.
  assert.strictEqual(m.money.standardValue, 2000)
  assert.strictEqual(m.money.discount, 400)
  assert.strictEqual(m.money.effectiveRate, 40)
  assert.ok(m.money.projected)
  const fig = { targetSec: 40 * 3600, standardRate: 50, billing: "package", parts: [pkg("2026-10-01", "2026-10-31", 31, 40, 1600, 0)] }
  const over = M.money(fig, 60 * 3600)
  assert.strictEqual(over.standardValue, 3000)
  assert.strictEqual(over.overSec, 20 * 3600)
  // The 20 h over are billed at the extra hour rate (the standard rate when unset).
  assert.deepStrictEqual([over.fee, over.overageNet, over.net], [1600, 1000, 2600])
  assert.strictEqual(over.effectiveRate, 43.33)
  // Each row against the standard rate: 40 h are 2.000 (400 off), the 20 h over 1.000 (none off).
  assert.deepStrictEqual([over.packageValue, over.packageDiscount, over.packageRate, over.overageValue, over.overageDiscount], [2000, 400, 40, 1000, 0])
  assert.strictEqual(M.discountLine(m.money, 40 * 3600, "€"), "Discount 400 € (20 %) on the 40h owed")
  assert.strictEqual(M.discountLine(over, 40 * 3600, "€"), "Package discount 400 € (20 %)")
  assert.strictEqual(M.extraDiscountLine(over, 50, "€"), "")
  // This cycle's extra hours at 40 instead of the standard 50.
  const cut = M.money(Object.assign({}, fig, { overageRate: 40, overageVat: 21 }), 60 * 3600)
  assert.deepStrictEqual([cut.overageNet, cut.overageValue, cut.overageDiscount, cut.net], [800, 1000, 200, 2400])
  assert.strictEqual(M.extraDiscountLine(cut, 50, "€"), "Extra hours discount 200 € (20 %) against 50 €/h")
  assert.strictEqual(M.extraDiscountLine(M.money(Object.assign({}, fig, { overageRate: 40, waived: true }), 60 * 3600), 50, "€"), "")
  assert.deepStrictEqual(M.checkCycleRate("50"), { error: "", value: 50 })
  assert.deepStrictEqual(M.checkCycleRate("47.5"), { error: "", value: 47.5 })
  assert.strictEqual(M.checkCycleRate("").error, "from 0 to 10000")
  assert.strictEqual(M.checkCycleRate("1.2.3").error, "from 0 to 10000")
  assert.strictEqual(M.checkCycleRate("10001").error, "from 0 to 10000")
  const waived = M.money(Object.assign({}, fig, { waived: true, overageRate: 45, overageVat: 21 }), 60 * 3600)
  assert.deepStrictEqual([waived.overageNet, waived.net, waived.gross, waived.overageWaived], [900, 1600, 1936, true])
  assert.deepStrictEqual([waived.overageValue, waived.overageDiscount, waived.standardValue, waived.discount], [1000, 1000, 3000, 1400])
  // 1.600 + 20 h at 45; VAT 336 on the fee and 189 on the extra hours.
  const billed = M.money(Object.assign({}, fig, { overageRate: 45, overageVat: 21 }), 60 * 3600)
  assert.deepStrictEqual([billed.net, billed.vat, billed.gross], [2500, 525, 3025])
})

test("chart geometry and series", () => {
  assert.strictEqual(M.niceHours(0.4), 1)
  assert.strictEqual(M.niceHours(7), 8)
  assert.strictEqual(M.niceHours(13), 15)
  assert.strictEqual(M.barHeight(0, 8, 80), 0)
  assert.strictEqual(M.barHeight(4, 8, 80), 40)
  assert.strictEqual(M.barHeight(20, 8, 80), 80)
  const days = M.daySeries(view(), NOW)
  assert.strictEqual(days.length, 7)
  assert.strictEqual(days[1].state, "current")
  assert.strictEqual(days[1].hours, 6.5)
  assert.strictEqual(days[2].state, "future")
  assert.strictEqual(days[0].label, "M")
  const weeks = M.weekSeries(view(), NOW)
  assert.strictEqual(weeks[0].state, "met")
  assert.strictEqual(weeks[1].state, "partial")
  assert.strictEqual(weeks[1].hours, 7.5)
  assert.strictEqual(weeks[1].label, "W44")
})

test("clock parsing", () => {
  assert.strictEqual(M.parseClock("11:00"), 660)
  assert.strictEqual(M.parseClock("9"), 540)
  assert.strictEqual(M.parseClock("930"), 570)
  assert.strictEqual(M.parseClock("9.30"), 570)
  assert.strictEqual(M.parseClock("24:00"), -1)
  assert.strictEqual(M.parseClock("x"), -1)
  assert.strictEqual(M.isoFromLocal("2026-10-27", 660), "2026-10-27T10:00:00Z")
  assert.strictEqual(M.isoFromLocal("2026-07-01", 660), "2026-07-01T09:00:00Z")
})

test("time boxes place and drop the colon", () => {
  // Typing 1, 7, 3, 0 one key at a time.
  let t = ""
  for (const k of "1730") t = M.autoColon(t + k, false)
  assert.strictEqual(t, "17:30")
  for (const k of "935") t = M.autoColon((t.length === 5 ? "" : t) + k, false)
  assert.strictEqual(t, "9:35")
  assert.strictEqual(M.autoColon("35", false), "3:5")
  assert.strictEqual(M.autoColon("9", false), "9")
  assert.strictEqual(M.autoColon("1730", false), "17:30")
  // Backspace from "17:30" down to "": the colon goes with the minutes.
  assert.strictEqual(M.autoColon("17:3", true), "17:3")
  assert.strictEqual(M.autoColon("17:", true), "17")
  assert.strictEqual(M.autoColon("17", true), "17")
  // A separator typed after the automatic one is dropped.
  assert.strictEqual(M.autoColon("17::", false), "17:")
  assert.strictEqual(M.autoColon("17:.", false), "17:")
  // Typed by hand: kept.
  assert.strictEqual(M.autoColon("9:", false), "9:")
  assert.strictEqual(M.autoColon("9.30", false), "9.30")
  assert.strictEqual(M.autoColon("17h", false), "17h")
})

test("editor rows: 11-16 and 17-now", () => {
  const rows = [{ date: "2026-10-27", from: 660, to: 960 }, { date: "2026-10-27", from: 1020, to: -1, open: true }]
  const r = M.checkRows(rows, NOW, true)
  assert.strictEqual(r.error, "")
  assert.strictEqual(r.workedSec, 5 * 3600 + 1.5 * 3600)
  assert.strictEqual(r.pausedSec, 3600)
  assert.deepStrictEqual(r.segments[1], { start: "2026-10-27T16:00:00Z", end: null })
  assert.strictEqual(M.checkRows(rows, NOW, false).error, "only the last segment can run on")
})

test("editor rows: a start ahead of now on today began the day before", () => {
  const early = Date.parse("2026-10-30T04:00:00Z") // Fri 05:00 Madrid
  const d = "2026-10-30"
  // 20:25 to now: Thu 20:25 to Fri 05:00.
  const open = M.checkRows([{ date: d, from: 20 * 60 + 25, to: -1, open: true }], early, true)
  assert.strictEqual(open.error, "")
  assert.deepStrictEqual(open.segments, [{ start: "2026-10-29T19:25:00Z", end: null }])
  assert.strictEqual(M.rowStartDate({ date: d, from: 1225, to: -1, open: true }, early), "2026-10-29")
  // 22:00 to 02:00 past midnight: Thu 22:00 to Fri 02:00.
  const night = M.checkRows([{ date: d, from: 22 * 60, to: 120 }], early, false)
  assert.strictEqual(night.error, "")
  assert.strictEqual(night.workedSec, 4 * 3600)
  assert.strictEqual(night.first, "2026-10-29T21:00:00Z")
  // Still refused: a segment that ends later today, and an end past now.
  assert.match(M.checkRows([{ date: d, from: 20 * 60, to: 22 * 60 }], early, false).error, /future/)
  assert.match(M.checkRows([{ date: d, from: 22 * 60, to: 6 * 60 }], early, false).error, /future/)
  // Another day, or a start already past, keeps its day.
  assert.strictEqual(M.rowStartDate({ date: "2026-10-29", from: 1225, to: -1, open: true }, early), "2026-10-29")
  assert.strictEqual(M.rowStartDate({ date: d, from: 180, to: -1, open: true }, early), d)
})

test("editor rows: errors", () => {
  const d = "2026-10-27"
  assert.strictEqual(M.checkRows([{ date: d, from: 600, to: 700 }, { date: d, from: 650, to: 720 }], NOW, false).error, "segments overlap")
  assert.match(M.checkRows([{ date: d, from: 1200, to: 1260 }], NOW, false).error, /future/)
  assert.strictEqual(M.checkRows([{ date: d, from: -1, to: 700 }], NOW, false).error, "start time missing")
  // End before start crosses midnight.
  const night = M.checkRows([{ date: "2026-10-25", from: 23 * 60, to: 60 }], NOW, false)
  assert.strictEqual(night.workedSec, 2 * 3600)
})

test("rows round-trip from segments", () => {
  const rows = M.rowsFromSegments([{ start: "2026-10-27T10:00:00Z", end: "2026-10-27T15:00:00Z", endReason: "lock" }, { start: "2026-10-27T16:00:00Z", end: null }])
  assert.deepStrictEqual(rows[0], { date: "2026-10-27", from: 660, to: 960, open: false, endReason: "lock", startIso: "2026-10-27T10:00:00Z", endIso: "2026-10-27T15:00:00Z" })
  assert.strictEqual(rows[1].open, true)
  const back = M.checkRows(rows, NOW, true)
  assert.strictEqual(back.segments[0].endReason, "lock")
})

test("labels and tags", () => {
  assert.strictEqual(M.dayLabel("2026-10-27"), "Tue 27 Oct")
  assert.strictEqual(M.weekRange("2026-10-26"), "26 Oct – 1 Nov")
  assert.strictEqual(M.monthLabel("2026-10"), "October 2026")
  assert.deepStrictEqual(M.parseTags(" Backend, review ,backend,, "), ["backend", "review"])
  assert.strictEqual(M.localHM("2026-10-27T13:02:00Z"), "14:02")
})

test("a start moved past its stored end is an error, not a lost segment", () => {
  const rows = M.rowsFromSegments([{ start: "2026-10-27T09:00:00Z", end: "2026-10-27T10:00:00Z", endReason: "manual" },
    { start: "2026-10-27T10:30:00Z", end: "2026-10-27T11:00:00Z", endReason: "stop" }])
  rows[0].from = 11 * 60 + 10
  const r = M.checkRows(rows, NOW, false)
  assert.strictEqual(r.error, "segment 1 ends before it starts")
  assert.strictEqual(r.row, 0)
})

test("a live session keeps every segment, seconds included", () => {
  const segs = [{ start: "2026-10-27T09:00:00Z", end: "2026-10-27T09:00:00Z", endReason: "manual" },
    { start: "2026-10-27T09:10:00Z", end: "2026-10-27T09:10:30Z", endReason: "manual" },
    { start: "2026-10-27T09:20:15Z", end: null }]
  const r = M.checkRows(M.rowsFromSegments(segs), NOW, true, "running")
  assert.strictEqual(r.error, "")
  assert.strictEqual(r.segments.length, 3)
  assert.strictEqual(r.segments[1].end, "2026-10-27T09:10:30Z")
  assert.strictEqual(r.segments[2].start, "2026-10-27T09:20:15Z")
  assert.strictEqual(r.segments[2].end, null)
  // The same rows outside a live session lose the short ones.
  assert.strictEqual(M.checkRows(M.rowsFromSegments(segs), NOW, true).segments.length, 1)
})

// A record that ended at 11:00:00, reopened with the time since as work.
const RECORD_END = "2026-10-27T10:00:00Z"
const JOINED = { start: RECORD_END, end: "2026-10-27T10:00:40Z", endReason: "manual" }

test("a reopened session's lone segment under a minute that joins the record is kept", () => {
  const r = M.checkRows(M.rowsFromSegments([JOINED]), NOW, false, "", RECORD_END)
  assert.strictEqual(r.error, "")
  assert.deepStrictEqual(r.segments, [JOINED])
  assert.deepStrictEqual([r.workedSec, r.joined, r.dropped], [40, 0, 0])
})

test("a segment under a minute that joins the record is kept before a longer one", () => {
  const later = { start: "2026-10-27T10:30:00Z", end: "2026-10-27T11:00:00Z", endReason: "stop" }
  const r = M.checkRows(M.rowsFromSegments([JOINED, later]), NOW, false, "", RECORD_END)
  assert.strictEqual(r.error, "")
  assert.deepStrictEqual(r.segments, [JOINED, later])
  assert.deepStrictEqual([r.workedSec, r.joined, r.dropped], [1840, 0, 0])
})

test("a separate segment under a minute is left out and counted as such", () => {
  const short = { start: "2026-10-27T10:10:00Z", end: "2026-10-27T10:10:30Z", endReason: "manual" }
  const later = { start: "2026-10-27T10:30:00Z", end: "2026-10-27T11:00:00Z", endReason: "stop" }
  const r = M.checkRows(M.rowsFromSegments([JOINED, short, later]), NOW, false, "", RECORD_END)
  assert.deepStrictEqual(r.segments, [JOINED, later])
  assert.strictEqual(r.dropped, 1)
  assert.strictEqual(M.droppedLine(r.dropped), "1 segment under a minute not counted")
  assert.strictEqual(M.droppedLine(2), "2 segments under a minute not counted")
  assert.strictEqual(M.droppedLine(0), "")
  // Alone, or with no record that ends where it starts, there is nothing to record.
  assert.match(M.checkRows(M.rowsFromSegments([short]), NOW, false, "", RECORD_END).error, /under a minute/)
  assert.match(M.checkRows(M.rowsFromSegments([JOINED]), NOW, false, "", "").error, /under a minute/)
})

test("a new row starts on the first minute free after the last end", () => {
  const rows = M.rowsFromSegments([{ start: "2026-10-27T09:00:00Z", end: "2026-10-27T10:14:37Z", endReason: "manual" }])
  assert.strictEqual(M.rowNextMinute(rows[0]), rows[0].to + 1)
  const whole = M.rowsFromSegments([{ start: "2026-10-27T09:00:00Z", end: "2026-10-27T10:14:00Z", endReason: "manual" }])
  assert.strictEqual(M.rowNextMinute(whole[0]), whole[0].to)
  // An edited end is a whole minute.
  rows[0].to = 700
  assert.strictEqual(M.rowNextMinute(rows[0]), 700)
})

test("a running session keeps its last segment open", () => {
  const closed = M.rowsFromSegments([{ start: "2026-10-27T09:00:00Z", end: "2026-10-27T10:00:00Z", endReason: "manual" }])
  const r = M.checkRows(closed, NOW, true, "running")
  assert.strictEqual(r.error, "the running segment must stay open")
  assert.strictEqual(r.row, 0)
  assert.strictEqual(M.checkRows(closed, NOW, false, "paused").error, "")
})

test("moving a running start earlier keeps it open", () => {
  const rows = M.rowsFromSegments([{ start: "2026-10-27T16:10:00Z", end: null }])
  rows[0].from = 17 * 60
  const r = M.checkRows(rows, NOW, true, "running")
  assert.deepStrictEqual(r.segments, [{ start: "2026-10-27T16:00:00Z", end: null }])
})

test("seconds survive an untouched row; short segments are left out", () => {
  const segs = [{ start: "2026-10-27T17:28:26Z", end: "2026-10-27T17:28:28Z", endReason: "manual" },
    { start: "2026-10-27T17:28:30Z", end: "2026-10-27T17:29:50Z", endReason: "stop" }]
  const r = M.checkRows(M.rowsFromSegments(segs), NOW, false)
  assert.strictEqual(r.error, "")
  assert.strictEqual(r.segments.length, 1)
  assert.strictEqual(r.segments[0].start, "2026-10-27T17:28:30Z")
  assert.strictEqual(r.segments[0].end, "2026-10-27T17:29:50Z")
  assert.match(M.checkRows(M.rowsFromSegments(segs.slice(0, 1)), NOW, false).error, /under a minute/)
  // An edited minute uses the wall time.
  const rows = M.rowsFromSegments(segs)
  rows[1].from = 17 * 60 + 30
  assert.strictEqual(M.checkRows(rows, NOW, false).segments[0].start, "2026-10-27T16:30:00Z")
})

// Review 2026-10-27 (Codex).
test("an untouched multi-day or DST segment keeps its instants", () => {
  const long = [{ start: "2026-10-25T08:00:00Z", end: "2026-10-27T10:00:00Z", endReason: "stop" }]
  const r = M.checkRows(M.rowsFromSegments(long), NOW, false)
  assert.strictEqual(r.error, "")
  assert.strictEqual(r.workedSec, 50 * 3600)
  assert.deepStrictEqual(r.segments[0], { start: long[0].start, end: long[0].end, endReason: "stop" })
  // Overnight across the DST change (25 Oct, 03:00 CEST -> 02:00 CET), with seconds.
  const night = [{ start: "2026-10-24T21:30:00Z", end: "2026-10-25T01:30:43Z", endReason: "lock" }]
  const n = M.checkRows(M.rowsFromSegments(night), NOW, false)
  assert.strictEqual(n.segments[0].end, "2026-10-25T01:30:43Z")
  assert.strictEqual(n.workedSec, 4 * 3600 + 43)
})

test("the open segment counts on every day and week it covers", () => {
  // Running since Monday 23:00 Madrid; now Tuesday 01:00.
  const now = Date.parse("2026-10-27T00:00:00Z")
  const v = view({ active: { closedSec: 0, pausedSec: 0, openStart: "2026-10-26T22:00:00Z" },
    today: { date: "2026-10-27", startAt: "2026-10-26T23:00:00Z", workedSec: 0 } })
  v.week.days = v.week.days.map(d => ({ date: d.date, workedSec: 0 }))
  v.week.workedSec = 0
  const days = M.daySeries(v, now)
  assert.strictEqual(days[0].hours, 1)
  assert.strictEqual(days[1].hours, 1)
  assert.strictEqual(M.weekLive(v, now).workedSec, 2 * 3600)
  // Running since Sunday 23:00 of the previous week.
  const w = view({ active: { closedSec: 0, pausedSec: 0, openStart: "2026-10-25T22:00:00Z" } })
  w.trend = [{ key: "2026-W43", start: "2026-10-19", workedSec: 0, targetSec: 43200 }, { key: "2026-W44", start: "2026-10-26", workedSec: 0, targetSec: 43200 }]
  const weeks = M.weekSeries(w, Date.parse("2026-10-26T00:00:00Z"))
  assert.strictEqual(weeks[0].hours, 1)
  assert.strictEqual(weeks[1].hours, 1)
})

// v2: cycles, prorated terms, companies.
test("cycles match worklog.py", () => {
  assert.deepStrictEqual(M.cycleBounds(21, "2026-10"), { first: "2026-10-21", last: "2026-11-20" })
  assert.strictEqual(M.cycleOf(21, "2026-10-20"), "2026-09")
  assert.strictEqual(M.cycleOf(21, "2026-10-21"), "2026-10")
  const seq = ["01", "02", "03", "04", "05"].map(m => M.cycleBounds(31, "2026-" + m))
  assert.deepStrictEqual(seq.map(b => b.first + "/" + b.last), ["2026-01-31/2026-02-27", "2026-02-28/2026-03-30",
    "2026-03-31/2026-04-29", "2026-04-30/2026-05-30", "2026-05-31/2026-06-29"])
  assert.strictEqual(M.cycleBounds(29, "2027-02").first, "2027-02-28")
  assert.strictEqual(M.cycleBounds(29, "2028-02").first, "2028-02-29")
  assert.deepStrictEqual(M.cycleBounds(1, "2026-02"), { first: "2026-02-01", last: "2026-02-28" })
  assert.strictEqual(M.cycleOf(31, "2026-03-30"), "2026-02")
  assert.strictEqual(M.shiftCycle("2026-12", 1), "2027-01")
  assert.strictEqual(M.shiftCycle("2026-01", -1), "2025-12")
  assert.strictEqual(M.cycleLabel(21, "2026-10"), "21 Oct to 20 Nov 2026")
  assert.strictEqual(M.cycleLabel(21, "2026-12"), "21 Dec 2026 to 20 Jan 2027")
  assert.strictEqual(M.cycleLabel(1, "2026-10"), "October 2026")
  assert.strictEqual(M.cycleName(21), "cycle 21st")
})

test("money: prorated package, hourly, mixed, none", () => {
  // A 30-day cycle, 40 h / 1.600 € then 50 h / 2.100 € from day 16: 20 + 25 h
  // owed, fees 800 + 1.050, worked exactly what is owed.
  const parts = [pkg("2026-11-01", "2026-11-15", 15, 40, 1600, 30 * 3600, 30), pkg("2026-11-16", "2026-11-30", 15, 50, 2100, 15 * 3600, 30)]
  const fig = { targetSec: 45 * 3600, standardRate: 50, billing: "package", parts: parts, livePart: 1 }
  const m = M.money(fig, 45 * 3600)
  assert.deepStrictEqual([m.net, m.vat, m.gross, m.standardValue, m.discount], [1850, 388.5, 2238.5, 2250, 400])
  const hourly = { billing: "hourly", targetSec: 0, livePart: 0,
    parts: [{ from: "2026-10-01", to: "2026-10-31", days: 31, billing: "hourly", vatPercent: 21, standardRate: 50, fee: 0, workedSec: 9 * 3600 }] }
  const h = M.money(hourly, 10 * 3600)  // one live hour on top
  assert.deepStrictEqual([h.net, h.gross, h.discount], [500, 605, null])
  const mixed = { billing: "mixed", targetSec: 24 * 3600, livePart: 1,
    parts: [parts[0], Object.assign({}, hourly.parts[0], { from: "2026-11-16", to: "2026-11-30", workedSec: 2 * 3600 })] }
  const x = M.money(mixed, 32 * 3600)
  assert.strictEqual(x.lines.length, 2)
  assert.strictEqual(x.net, 800 + 100)
  assert.strictEqual(x.discount, null)
  const none = M.money({ billing: "none", targetSec: 0, parts: [{ billing: "none", vatPercent: 0, standardRate: 0, fee: 0, workedSec: 3600 }] }, 3600)
  assert.strictEqual(none.net, 0)
})

test("month lines", () => {
  const base = { targetSec: 40 * 3600, expectedSec: 30 * 3600, daysLeft: 5, billing: "package", currency: "€", standardRate: 50,
    parts: [pkg("2026-10-21", "2026-11-20", 31, 40, 1600, 0)], livePart: 0 }
  assert.strictEqual(M.monthLine(M.cycleLive(Object.assign({}, base, { workedSec: 20 * 3600 }), 0)), "20h of 40h · 20h left · 5 days left")
  assert.strictEqual(M.monthLine(M.cycleLive(Object.assign({}, base, { workedSec: 36 * 3600, daysLeft: 0 }), 0)), "36h of 40h · 4h short")
  assert.strictEqual(M.monthLine(M.cycleLive(Object.assign({}, base, { workedSec: 43 * 3600, daysLeft: 0 }), 0)), "43h of 40h · +3h over the package")
  const hourly = { targetSec: 0, expectedSec: 0, daysLeft: 3, billing: "hourly", currency: "€", workedSec: 10 * 3600, livePart: 0,
    parts: [{ billing: "hourly", vatPercent: 21, standardRate: 50, fee: 0, workedSec: 10 * 3600 }] }
  assert.strictEqual(M.monthLine(M.cycleLive(hourly, 0)), "10h · 500 € at 50 €/h")
  assert.strictEqual(M.weekLine({ workedSec: 3600, targetSec: 0 }), "1h this week")
})

test("money summary: one line per kind of terms", () => {
  const base = { targetSec: 40 * 3600, expectedSec: 30 * 3600, daysLeft: 5, billing: "package", currency: "€", standardRate: 50, overageRate: 50,
    parts: [pkg("2026-10-21", "2026-11-20", 31, 40, 1600, 0)], livePart: 0 }
  assert.deepStrictEqual(M.moneySummary(M.cycleLive(Object.assign({}, base, { workedSec: 20 * 3600 }), 0)), { label: "Package · 40,00 €/h", amount: "1.600 €" })
  // 10 h over at 50: 2.100 for 50 h.
  assert.deepStrictEqual(M.moneySummary(M.cycleLive(Object.assign({}, base, { workedSec: 50 * 3600 }), 0)), { label: "Package + extra · 42,00 €/h", amount: "2.100 €" })
  assert.deepStrictEqual(M.moneySummary(M.cycleLive(Object.assign({}, base, { workedSec: 50 * 3600, waived: true }), 0)), { label: "Package · 32,00 €/h", amount: "1.600 €" })
  const hourly = { targetSec: 0, expectedSec: 0, daysLeft: 3, billing: "hourly", currency: "€", workedSec: 10 * 3600, livePart: 0,
    parts: [{ billing: "hourly", vatPercent: 21, standardRate: 50, fee: 0, workedSec: 10 * 3600 }] }
  assert.deepStrictEqual(M.moneySummary(M.cycleLive(hourly, 0)), { label: "10h at 50 €/h", amount: "500 €" })
  const none = { targetSec: 0, expectedSec: 0, daysLeft: 3, billing: "none", currency: "€", workedSec: 3600, livePart: 0,
    parts: [{ billing: "none", vatPercent: 0, standardRate: 0, fee: 0, workedSec: 3600 }] }
  assert.deepStrictEqual(M.moneySummary(M.cycleLive(none, 0)), { label: "No terms for this cycle", amount: "" })
})

test("open segment counts only for its company", () => {
  const v = view({ currentCompany: "c_a", active: { company: "c_b", closedSec: 0, pausedSec: 0, openStart: "2026-10-27T16:00:00Z" } })
  assert.strictEqual(M.weekLive(v, NOW).workedSec, 6 * 3600)
  v.active.company = "c_a"
  assert.strictEqual(M.weekLive(v, NOW).workedSec, 7.5 * 3600)
})

test("terms check", () => {
  const ok = { from: "2026-11-16", billing: "package", monthlyHours: 50, monthlyFee: 2100, vatPercent: 21, standardRate: 50, weeklyGuideHours: 12, currency: "€" }
  assert.deepStrictEqual(M.checkTerms(ok), { error: "", field: "" })
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { from: "2026-02-30" })).field, "from")
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { monthlyHours: 0 })).field, "monthlyHours")
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { vatPercent: 101 })).field, "vatPercent")
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { currency: "EUROS" })).field, "currency")
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { overageRate: "x" })).field, "overageRate")
  assert.strictEqual(M.checkTerms(Object.assign({}, ok, { billing: "hourly", monthlyHours: "" })).field, "")
  assert.strictEqual(M.nextInList(["a", "b", "c"], "c", 1), "a")
  assert.strictEqual(M.nextInList(["a", "b", "c"], "a", -1), "c")
})

test("month page series", () => {
  const month = { company: "c_a", start: "2026-10-21", end: "2026-11-20",
    days: [], weeks: [{ key: "2026-W43", start: "2026-10-19", workedSec: 3600, daysInCycle: 5, targetSec: 43200 }] }
  for (let i = 0; i < 31; i++) month.days.push({ date: M.addDays("2026-10-21", i), workedSec: 0, termsStart: i === 16 })
  const v = view({ currentCompany: "c_a", active: { company: "c_a", closedSec: 0, pausedSec: 0, openStart: "2026-10-27T16:00:00Z" } })
  const d = M.cycleDaySeries(month, v, NOW)
  assert.strictEqual(d.series.length, 31)
  assert.strictEqual(d.series[0].label, "21")
  assert.strictEqual(d.series[1].label, "")
  assert.strictEqual(d.series[5].label, "26")  // Monday
  assert.deepStrictEqual(d.markers, [16])
  assert.match(d.series[16].readout, /new terms$/)
  assert.strictEqual(d.series[6].hours, 1.5)
  assert.strictEqual(d.series[6].state, "current")
  const w = M.cycleWeekSeries(month, v, NOW)
  assert.match(w[0].readout, /\(5 days in this cycle\)$/)
})

test("session tooltip", () => {
  const s = { summary: "Did it", tags: ["a"], segments: [{ start: "2026-10-27T13:02:00Z", end: "2026-10-27T14:10:00Z", endReason: "lock" },
    { start: "2026-10-27T14:28:00Z", end: "2026-10-27T17:30:00Z", endReason: "stop" }] }
  assert.strictEqual(M.sessionTip(s, "Acme Studio"), "Did it\n14:02 to 15:10 (lock) · 15:28 to 18:30\na\nAcme Studio")
})

// Codex review 2026-10-28.
test("money rounds half up to the cent, as worklog.py cents()", () => {
  const fig = { billing: "hourly", targetSec: 0, livePart: 0,
    parts: [{ from: "2026-10-01", to: "2026-10-31", days: 31, billing: "hourly", vatPercent: 0, standardRate: 50.01, fee: 0, workedSec: 1800 }] }
  assert.strictEqual(M.money(fig, 1800).net, 25.01)
})

test("hourly cycle with two rates is not one rate", () => {
  const p = (from, to, rate) => ({ from: from, to: to, days: 15, billing: "hourly", vatPercent: 0, standardRate: rate, fee: 0, workedSec: 3600 })
  const fig = { billing: "hourly", targetSec: 0, expectedSec: 0, daysLeft: 0, currency: "€", workedSec: 7200, livePart: 1,
    parts: [p("2026-11-01", "2026-11-15", 50), p("2026-11-16", "2026-11-30", 100)] }
  const live = M.cycleLive(fig, 0)
  assert.strictEqual(live.money.net, 150)
  assert.strictEqual(M.uniformHourly(live.money), false)
  assert.strictEqual(M.monthLine(live), "2h · 150 €")
})

// Found by the 0.3.0 review.

test("half a cent rounds up, as worklog.py cents", () => {
  const fig = { billing: "package", targetSec: 3600, standardRate: 50, livePart: 0,
    parts: [{ from: "2026-10-01", to: "2026-10-31", days: 31, billing: "package", vatPercent: 10, standardRate: 50, fee: 10.05, workedSec: 0 }] }
  const m = M.money(fig, 0)
  assert.deepStrictEqual([m.vat, m.gross], [1.01, 11.06])
})

test("a live segment across a change of terms is billed on both sides", () => {
  const part = (from, to, rate) => ({ from: from, to: to, days: 1, billing: "hourly", vatPercent: 0, standardRate: rate, fee: 0, workedSec: 0 })
  const month = { billing: "hourly", targetSec: 0, expectedSec: 0, daysLeft: 3, currency: "€", workedSec: 0, livePart: 1,
    startAt: "2026-09-30T22:00:00Z", parts: [part("2026-10-01", "2026-10-27", 50), part("2026-10-28", "2026-10-31", 100)] }
  // 23:00 to 01:00 in Madrid: one hour at 50, one at 100.
  const view = { state: "running", currentCompany: "c_0001", month: month,
    active: { company: "c_0001", openStart: "2026-10-27T22:00:00Z" } }
  assert.strictEqual(M.monthLive(view, Date.parse("2026-10-28T00:00:00Z")).money.net, 150)
})

test("a day row counts the live segment to the next local midnight", () => {
  const view = { state: "running", active: { company: "c_0001", openStart: M.isoFromLocal("2026-03-29", 0) } }
  // 29 March 2026 lasts 23 hours in Madrid.
  assert.strictEqual(M.dayOpenSec({ company: "c_0001" }, view, Date.parse("2026-03-30T00:00:00Z"), "2026-03-29"), 23 * 3600)
})

test("a row ends on its own day, the next, or days later", () => {
  const rows = M.rowsFromSegments([
    { start: "2026-10-27T08:00:00Z", end: "2026-10-27T10:00:00Z" },
    { start: "2026-10-27T22:00:00Z", end: "2026-10-28T01:00:00Z" },   // 23:00 to 02:00 Madrid
    { start: "2026-10-27T15:00:00Z", end: "2026-10-30T09:00:00Z" },   // three days later
    { start: "2026-10-27T15:00:00Z", end: null }])
  assert.deepStrictEqual(rows.map(M.rowEndDays), [0, 1, 3, 0])
  // Typed over: only the minutes are known, an earlier end means the next day.
  assert.strictEqual(M.rowEndDays({ date: "2026-10-27", from: 23 * 60, to: 30, endIso: "" }), 1)
  assert.strictEqual(M.rowEndDays(Object.assign({}, rows[2], { to: 18 * 60 })), 0)  // 16:00 to 18:00
})

test("the cycle and the week lines say which they are about", () => {
  assert.strictEqual(M.cycleLeftLine({ remainingSec: 38 * 3600 + 9 * 60, daysLeft: 24 }), "38h 09m left in 24 days")
  assert.strictEqual(M.cycleLeftLine({ remainingSec: 3600, daysLeft: 1 }), "1h left in 1 day")
  assert.strictEqual(M.cycleLeftLine({ remainingSec: 0, daysLeft: 3 }), "package done")
  assert.strictEqual(M.weekGuideLine({ workedSec: 7 * 3600 + 50 * 60, targetSec: 10 * 3600, remainingSec: 2 * 3600 + 10 * 60, done: false }),
    "Week guide: 7h 50m of 10h, 2h 10m to go")
  assert.strictEqual(M.weekGuideLine({ workedSec: 11 * 3600, targetSec: 10 * 3600, remainingSec: 0, done: true }), "Week guide: 11h of 10h, done")
  assert.strictEqual(M.weekGuideLine({ workedSec: 3600, targetSec: 0 }), "This week 1h")
})

test("the pace says it is the cycle's pace", () => {
  assert.strictEqual(M.paceLine({ balanceSec: -(2 * 3600 + 18 * 60) }), "2h 18m behind pace")
  assert.strictEqual(M.paceLine({ balanceSec: 3600 }), "1h ahead of pace")
  assert.strictEqual(M.paceLine({ balanceSec: 600 }), "on pace")
})

test("an hour typed alone parses with its automatic colon", () => {
  assert.strictEqual(M.parseClock(M.autoColon("17", false)), 17 * 60)
  assert.strictEqual(M.parseClock(M.autoColon("09", false)), 9 * 60)
  assert.strictEqual(M.parseClock("17h"), 17 * 60)
  assert.strictEqual(M.parseClock("17:4"), -1)
})

test("a start minutes ahead is refused, not moved a day back", () => {
  const early = Date.parse("2026-10-30T04:00:00Z") // Fri 05:00 Madrid
  const d = "2026-10-30"
  const r = M.checkRows([{ date: d, from: 5 * 60 + 2, to: -1, open: true }], early, true)
  assert.match(r.error, /future/, "got " + JSON.stringify(r))
  // Either side of the minute's tolerance: no 24 h segment, never a negative one.
  const a = M.checkRows([{ date: d, from: 5 * 60 + 1, to: -1, open: true }], early + 1000, true)
  assert.strictEqual(a.workedSec, 0)
  const b = M.checkRows([{ date: d, from: 5 * 60 + 1, to: -1, open: true }], early - 1000, true)
  assert.match(b.error, /future/)
  // The overnight case still goes to the day before.
  assert.strictEqual(M.rowStartDate({ date: d, from: 13 * 60 + 1, to: -1, open: true }, early), "2026-10-29")
  assert.strictEqual(M.rowStartDate({ date: d, from: 12 * 60 + 59, to: -1, open: true }, early), d)
})

test("a session's billing cycle: the one before, its own and the next", () => {
  var c = M.billChoices(21, "2026-10-19", "")
  assert.deepStrictEqual(c.map(x => x.key), ["2026-08", "2026-09", "2026-10"])
  assert.deepStrictEqual(c.map(x => x.value), ["2026-08", "", "2026-10"])
  assert.deepStrictEqual(c.map(x => x.on), [false, true, false])
  assert.strictEqual(c[2].label, "21 Oct to 20 Nov 2026")
  assert.deepStrictEqual(M.billChoices(21, "2026-10-19", "2026-10").map(x => x.on), [false, false, true])
  // A stored cycle further away stays on the list.
  assert.deepStrictEqual(M.billChoices(1, "2026-10-19", "2027-01").map(x => x.key), ["2026-09", "2026-10", "2026-11", "2027-01"])
})

test("carried hours of a cycle in one line", () => {
  assert.strictEqual(M.carriedLine({ carriedSec: 7200, carriedOutSec: 0 }), "2h from other dates billed in this cycle")
  assert.strictEqual(M.carriedLine({ carriedSec: 7200, carriedOutSec: 5400 }),
    "2h from other dates billed in this cycle · 1h 30m of these days billed in another cycle")
  assert.strictEqual(M.carriedLine({ carriedSec: 0, carriedOutSec: 0 }), "")
  assert.strictEqual(M.carriedLine(null), "")
  var s = { summary: "Did it", segments: [{ start: "2026-10-19T08:00:00Z", end: "2026-10-19T09:00:00Z" }], tags: [] }
  assert.strictEqual(M.sessionTip(s, "", "21 Oct to 20 Nov 2026"), "Did it\n10:00 to 11:00\nBilled in 21 Oct to 20 Nov 2026")
})

test("reopen: when the last session ended, its button, page and review line", () => {
  // NOW is Tue 27 Oct 18:30 in Madrid.
  assert.strictEqual(M.whenShort("2026-10-27T10:40:00Z", NOW), "11:40")
  assert.strictEqual(M.whenShort("2026-10-26T17:20:00Z", NOW), "Mon 18:20")
  assert.strictEqual(M.whenShort("2026-10-21T17:20:00Z", NOW), "Wed 19:20")
  assert.strictEqual(M.whenShort("2026-10-20T17:20:00Z", NOW), "20 Oct 19:20")
  assert.strictEqual(M.reopenLabel({ end: "2026-10-27T10:40:00Z" }, NOW), "Reopen 11:40")
  assert.strictEqual(M.reopenLabel({ end: "2026-10-26T17:20:00Z" }, NOW), "Reopen Mon")
  assert.strictEqual(M.reopenLabel({ end: "2026-10-20T17:20:00Z" }, NOW), "Reopen 20 Oct")
  assert.strictEqual(M.reopenLabel(null, NOW), "")
  assert.strictEqual(M.reopenAgoSec({ end: "2026-10-27T17:29:30Z" }, NOW), 30)
  assert.strictEqual(M.reopenAgoSec({ end: "2026-10-27T17:31:00Z" }, NOW), 0)
  assert.strictEqual(M.reopenAgoSec({ end: "bad" }, NOW), 0)
  assert.strictEqual(M.reopenAgoSec(null, NOW), 0)
  assert.strictEqual(M.reopenEndedLine({ end: "2026-10-27T10:40:00Z" }, NOW), "The session ended at 11:40, 6h 50m ago.")
  assert.strictEqual(M.reopenEndedLine({ end: "2026-10-26T17:20:00Z" }, NOW), "The session ended Mon 18:20, 24h 10m ago.")
  assert.strictEqual(M.reopenEndedLine(null, NOW), "")
  assert.strictEqual(M.continuesLine({ start: "2026-10-27T07:00:00Z", workedSec: 2 * 3600 + 900 }, NOW),
    "Adds to the session of 08:00, 2h 15m so far")
  assert.strictEqual(M.continuesLine(null, NOW), "")
})

test("reopen: the Track page leaves out the record a continuation adds to", () => {
  var recent = [{ id: "s_b" }, { id: "s_a" }, { id: "s_c" }]
  assert.deepStrictEqual(M.recentShown(recent, { id: "s_a" }).map(function(s) { return s.id }), ["s_b", "s_c"])
  assert.deepStrictEqual(M.recentShown(recent, null), recent)
  assert.deepStrictEqual(M.recentShown(null, { id: "s_a" }), [])
})
