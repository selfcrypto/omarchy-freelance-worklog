# Decisions

Append-only. One entry per decision a future session would otherwise re-litigate or silently
contradict. Newest last. Navigate by grepping titles or the index; never read this file in full.

Format:

```
## YYYY-MM-DD · short title
**Decision.** What was decided.
**Why.** The reason, briefly. Who asked, if someone did.
**Alternative rejected.** What was not chosen, and what it would have cost.
```

Titles are never changed once cited from another file.

## Index

- `Monthly package is the contract` · `CLAUDE.md` (local guide, not published)
- `JSON files and a Python helper` · `CLAUDE.md` (local guide, not published)

## 2026-10-27 · Built, not installed from the marketplace
**Decision.** Own plugin. The closest ones (omaTime, Rimuru Time Tracker, OmaTrack) each miss the end-of-session summary with confirmation, a monthly package view or pause/resume.
**Why.** Kike asked for start/pause/resume, a summary and confirmation at the end, charts and trend.
**Alternative rejected.** omaTime: no target, no trend, no end flow.

## 2026-10-27 · Monthly package is the contract
**Decision.** A package is a fixed number of hours per cycle for a fixed fee, whatever the cycle's length. The weekly hours are a guide; double one week and none the next is fine. Pace = owed hours × days elapsed / days in the cycle.
**Why.** Kike, 2026-10-27, chose a fixed monthly figure over weekly hours × days/7 and over counting Mondays.
**Alternative rejected.** A weekly target as the main figure: wrong for a monthly fee.

## 2026-10-27 · Package price against the standard rate
**Decision.** The month card and the monthly report show the value at the standard rate, the package fee and the discount. The value uses max(worked, owed hours), so early in the cycle it shows the full package.
**Why.** Kike asked to see the real cost against the discounted one.
**Alternative rejected.** Value of hours worked so far only: shows a "negative discount" in the first days.

## 2026-10-27 · JSON files and a Python helper
**Decision.** `worklog.json` + `active.json` written only by `worklog.py` (flock, temp file, os.replace, daily backup). Sessions are lists of segments; a pause is the gap, its reason on the segment it ended.
**Why.** About 300 sessions a year; jq and a copy are enough; stdlib unittest runs without the shell; zoneinfo for DST.
**Alternative rejected.** SQLite: hardening for a few hundred rows. QML writing files: no atomic write or lock, no tests.

## 2026-10-27 · Ask on return, never auto-resume
**Decision.** Lock, idle (15 min, back-dated), suspend and shutdown pause the session. On return the panel opens on the away page: resume (time away not counted), count it as work, stay paused, end.
**Why.** Kike: idle pause "nice but ask when coming back to resume".
**Alternative rejected.** Auto-resume on unlock: counts or drops time without asking.

## 2026-10-27 · Rounding only in reports
**Decision.** `reportRoundingMinutes` 0 or 15, applied per session in exports. Storage and the panel stay exact.
**Why.** Kike: quarters would be fine if they add no complexity.
**Alternative rejected.** Rounding at confirm: loses the real data.

## 2026-10-27 · UI in English, reports in English or Spanish
**Decision.** Panel in English; `reportLanguage` `en` or `es` for exports, Spanish number format for money in both.
**Why.** Kike, 2026-10-27.
**Alternative rejected.** Spanish UI: the shell and the other plugins are English.

## 2026-10-27 · Panel keys and no PanelKeyCatcher
**Decision.** The panel handles its own keys (power-saving pattern); `SUPER+ALT+W` toggles, `SUPER+ALT+SHIFT+W` ends. The panel itself has no global key.
**Why.** The stock catcher eats h/j/k/l/x; `SUPER+ALT+CTRL+W` is Omarchy's weather toggle.
**Alternative rejected.** The spec's third binding, which collided.

## 2026-10-27 · Charts drawn with Rectangles
**Decision.** `WeekChart.qml` uses Rectangles: bars at most 24 px, rounded data end and square baseline, theme accent vs 0.45 foreground, dashed target line, hover readout in the card header.
**Why.** A dozen bars need no repaint logic and pick up theme colors through bindings; on/off never relies on hue.
**Alternative rejected.** Canvas: repaint plumbing for static bars.

## 2026-10-27 · Multi-line TextEdit accepted
**Decision.** Superseded on 2026-10-28 by `KeyField instead of Qt text controls`.

## 2026-10-27 · Codex review fixes
**Decision.** All 13 findings of the Codex review (gpt-6.1-sol, medium; report in `~/.local/state/codex-review/omarchy-worklog-20261027-1837/`) were confirmed against the code and fixed, each with a test that fails on the earlier code: confirm idempotent by session id (and recover drops an active session already in the log); exports clip segments to the period; resume and unpause write the heartbeat; unpause checks overlaps; the editor keeps an untouched end's instant whatever its date; `TimeField` holds typed text; the open segment counts on each day and week it covers; a date change refreshes the view; a parseable but malformed `worklog.json` is refused with the session number and left untouched (never set aside); backups are written to a temp file and renamed; the data dir is forced to 0700 and symlinks refused; CSV cells starting with = + - @ get a leading quote.
**Why.** Billing data: double counting, lost or shifted hours and inflated monthly reports were all reachable.
**Alternative rejected.** Setting a malformed file aside like an unparseable one: it would empty the visible history over one bad record.

## 2026-10-28 · Re-prime keyboard focus when the service switches an open panel

The stock `KeyboardPanel` grabs the keyboard (75 ms Exclusive, then OnDemand) only when it opens. A panel left open while the keyboard moved to a window on another monitor would show the away prompt or the review without keys. `Panel.qml` (`onRequestedPageChanged`) clears `focusPrimed` and calls `beginFocusPrime()`, the same steps an open takes. Seen once in a wtype test on 2026-10-27, not reproduced since.

## 2026-10-28 · v2: companies and contract terms in the data file

Kike asked how to switch companies and change the terms; then for a month view, mid-month changes, better reports and billed extra hours. The design (by Fable) decided: terms in `worklog.json` (history, versioned with the sessions); `client` renamed `company`; billing cycle anchored per company (`cycleDay`), periods carry terms and start on a date; no terms before the first period means uncontracted hours, shown and not billed; mid-cycle changes prorate owed hours and fee by days per part; `billing` is a field (package, hourly); the track page shows the current company, "all companies" lives on the month page; reports in Markdown, CSV and HTML, no PDF in the helper. Changes made while coding:

- The migration makes a generic company ("Company", calendar cycle, terms from the v1 settings, from the first day of the earliest session's month, or of a pending v1 session), not the maintainer's client: the plugin is public. A real company is named and given its cycle and terms on the companies page.
- `contract set --replace <date>` moves a period (the spec made `from` read-only); the form edits the date in place.
- "All companies" on the month page and the all-companies month export use each company's cycle that starts in the shown month (the spec said the cycle holding the month's first day, which showed a 21st-anchored company's previous cycle for October).
- Extra hours (Kike, 2026-10-28: "Each contract should have a price for the excess hours and an option to waive them on the final report"): `overageRate` on every package period, default the standard rate; hours over the owed hours of a pure package cycle are billed at the day-weighted rate with the VAT of the last package part. `waived` on the company lists the cycle keys whose extra hours are off the invoice; the report still lists them as waived. Mixed cycles bill no extra hours.
- The month page's target line is the owed hours per working day (owed / days × 7 / 5), a hint like the week chart's.

## 2026-10-28 · Display name Freelance Worklog

Kike: "Thinking about changing the name to Freelance Worklog". The name says who it is for and keeps it apart from the screen-time and generic time trackers in the marketplace. Only the display name changed: the plugin id `io.github.selfcrypto.worklog`, the IPC target `worklog` and the data folder stay, so nothing needs a reinstall. A gear button on the track and month pages opens the companies page (Kike: "having to press Shift+c is weird"); `C` stays as the key.

## 2026-10-28 · Codex review of v2

`codex-review` gpt-6.1-sol, medium; 13 findings, each checked against the code and real (the review-company one was already fixed). Choices made in the fixes:

- One currency per cycle: a period that changes the currency must start on a cycle's first day (also checked when the cycle day changes). Converting currencies is out of scope.
- Money is rounded half up to the cent in both `worklog.py` (`cents`) and `Model.js` (`round2`), so the panel and the reports never differ by a cent.
- Money in reports uses Spanish separators in both languages (the v2 design, and how the panel shows it).
- Stored data is checked strictly (types, every key); only CLI and form input is coerced.
- A report row's seconds go to the terms parts where its segments fall; with rounding, the difference goes to the part with most.
- Markdown reports escape every text line (no links, images or HTML from the data).

## 2026-10-28 · KeyField instead of Qt text controls
**Decision.** Every text field is a `KeyField`: a plain `Text` with a caret character, keys taken one by one, Tab/Escape/Ctrl+Enter passed out through `unhandledKey`. The clipboard is read only on Ctrl+V or Shift+Insert, through `timeout -k 1 2 wl-paste --no-newline --type text/plain`, stopped past 4096 bytes. No editable Qt text control is left.
**Why.** On Qt 6.12 an editable Qt text control reads every clipboard change through an uncapped Wayland receive loop; the marketplace review blocks them (Power Saving 1.4.4, OmaCal 1.1.0).
**Alternative rejected.** The stock `TextField` and a `TextEdit` for the summary: a verification blocker.

## 2026-10-28 · Neutral default terms
**Decision.** A fresh install's company starts at 40 h, 2.000 a cycle, 50 an hour (extra hours too), VAT 21 %, a 10 h weekly guide. v1 settings still seed the first company; an extra hour rate not given follows the standard rate.
**Why.** The previous defaults were the maintainer's real contract; the repo is public.

## 2026-10-28 · Helper arguments on stdin
**Decision.** The shell runs `timeout -k 3 15 python3 -I worklog.py --stdin` and writes the argument list as one JSON array of strings on stdin (`onStarted`: `write`, then `stdinEnabled = false` for EOF; capped at 1 MiB in `stdin_argv`). The argv form stays for the CLI and tests of it. Refusal texts name no company or tag, and the export toast gives counts and the folder, because `omarchy-notification-send` takes its text on argv.
**Why.** Marketplace review of 0.2.0 (#13084): `/proc/*/cmdline` is readable by other local users, and the arguments carried summaries, tags, company names and terms.
**Alternative rejected.** Moving only `--summary` and `--tags` off argv: company names and contract terms would still show; a temp file per call: more files to create, protect and clean up than a pipe.

## 2026-10-28 · Panel design shared with Power Saving and WireGuard
**Decision.** The same language as the sibling plugins, adapted to several pages: the hero stays at the top and the key hints at the bottom (`footerKeys`, at most one line per page), the page scrolls between them. Track opens on one live card (clock, controls, today), then a compact cycle card (pace, this week, `moneySummary`), three recent sessions, and one activity chart switching between this week and 8 weeks (`a`). Month shows the package, one chart by day or by week with a legend for the dashed guide and the terms markers, then the day list with its actions above it. Long card figures wrap under the title; chips are capped in width with the full name in a tooltip.
**Why.** Kike found the panel plain and long next to the refactored siblings. Codex (gpt-6-astra, medium) ranked the same changes independently: one dominant live card, the month's sessions before the analytics, a stable frame.
**Alternative rejected.** Copying the siblings' single page and one-line rows: Worklog needs several pages, forms and date lists. Keeping all four cards on Track: the trend and the week chart crowded the clock off the first screen.

## 2026-10-28 · Month day rows in the accent
**Decision.** A day row on the month page has an accent tint (stronger for today, strongest when selected) and the rows have a small gap.
**Why.** Kike: the day list was messy to read; the tint makes each day the head of its sessions.

## 2026-10-28 · KeyField scrolls to the caret
**Decision.** The text up to the caret is measured (`TextMetrics` on one line, a hidden wrapped `Text` on many) and the view keeps the caret's end, or its line, inside the box. No layout queries on the shown Text and no Qt text control.
**Why.** Found by Astra: after Home on a long line the caret sat 148 px left of the box and edits happened out of view. Tests in `tests/qml/tst_keyfield.qml` fail on 0.2.1.

## 2026-10-28 · Fanned preview with three captures
**Decision.** `preview.png` keeps the siblings' left column (name, tagline, three bullets) and shows three real captures on the right: Track in front, Month and the review behind, tilted 6°. Procedure in `docs/runbooks/preview.md`.
**Why.** Kike: the app has several sections, a single capture shows one; fanning them was his idea. The flat stagger was made too and looked static.
**Alternative rejected.** One capture like the siblings: hides the month page and the review, which are what sets the plugin apart.

## 2026-10-28 · Fixes from the 0.3.0 review
**Decision.** Codex (gpt-6.1-sol, medium) reported eight defects, all reproduced and fixed with tests that fail on 0.2.1:
- Paste: `SplitParser { splitMarker: "" }` hands over chunks as they arrive (64 KB), so a clipboard with no newline is no longer buffered whole; the cap counts UTF-8 bytes (`utf8Cut`), cut at a whole character. `tests/paste/run.sh` checks the producer is stopped under 1 MB and that 4096 bytes are kept, in ASCII and in two-byte characters.
- Money: `cents` and `round2` round the hundredths to six places before half up; 10,05 at 10 % VAT is 1,01, not 1,00. This can change a past cycle's VAT by a cent where it was exactly half a cent, which was the bug.
- Live money: `cycleLive` takes the live seconds per terms part (`openSecByPart`), so a session running across a change of terms is billed at both rates before it pauses.
- `resume` refuses a time in the future and runs the overlap check `unpause` already ran.
- Reports print a VAT rate as given (`fmt_rate`: 7,5 %), not rounded to whole points.
- The month page lists a session under every day it has work on (`session_days`), so hours entering from the previous day or cycle have a row to open.
- KeyField keeps the caret's line in view with two probes: the text to the end of the caret's word wraps exactly as shown, and the caret's line ends no lower than that and at most one line below the text up to the caret; the lower bound is kept in view. Predicting Qt's breaks inside a word (a URL breaks at `/`, `?`, `&`) was tried and failed. Checked against a read-only TextEdit oracle at every caret position of six texts (words, a long word, URLs, hyphens), kept out of the repo, which has no Qt text controls; `scrolledY` gives the repo tests an independent check.
- A month day row counts the live segment to the next local midnight (`dayOpenSec`), so DST days are 23 or 25 hours, as in the chart.
**Why.** Asked by Kike as the review before releasing 0.3.0. A focused Sol re-check confirmed six fixes and found the paste byte count and long-word caret incomplete; both were then fixed as above.

## 2026-10-28 · Neutral figures in the tests
**Decision.** Test fixtures use a 40 h / 1.600 € package at 50 €/h with a 10 h weekly guide (a second period 50 h / 2.100 €, hourly 50 and 100 €/h); every expected value was recomputed by hand from those terms, with the arithmetic in a comment where it is not obvious. Code comments quote the same figures.
**Why.** Kike: the old fixtures were a real contract and a real rate, in a public repo.
**Alternative rejected.** Scaling the old numbers: they would still read as the real contract.

## 2026-10-28 · Forms regrouped, render check
**Decision.** The contract form has three titled groups (period and billing with the currency; the package: hours, fee, extra hour rate; rates and tax: standard rate, VAT, weekly guide) and one line saying what the standard rate and the guide are for. The session form shows the session's day in its Time header, "+N days" after an end on a later day (`rowEndDays`), the pause reason and a later row's day in the duration caption instead of a chip, and keeps the remove button's place with one row. `tests/render/run.sh` renders the session form and the chart under `qs` at 280 and 400 px in a dark and a light palette with long text, and fails when anything spills past the edges or a text is wider than its box without eliding or wrapping. It found the editor's company chips overflowing (now capped like the panel's) and the totals line overflowing at 280 px (now wraps).
**Why.** Astra's items 5 and 8, asked by Kike. Panel.qml needs the whole shell, so the contract form is checked live, not in the render check.
**Alternative rejected.** Extracting shared components into their own files: the panel's and the editor's chips differ in their palette source; one copy each with the same rules was cheaper than a shared API.

## 2026-10-28 · 0.3.1 replaces 0.3.0 in #13095
**Decision.** 0.3.0 was never approved, so #13095 was retitled to 0.3.1 and pointed at its commit instead of publishing 0.3.0 first. Tag `v0.3.0` stays where it was.
**Why.** Kike chose it, as for Power Saving 1.6.0 replacing 1.5.0.

## 2026-10-28 · Cycle and week lines name their scope
**Decision.** Under the cycle meter the line reads "behind 2h 32m · 38h 09m left in 24 days" (`cycleLeftLine`); the week line reads "Week guide: 9h 50m of 12h, 2h 10m to go" (`weekGuideLine`), without a per-day figure.
**Why.** Kike: "This week … · 25m a day" sat under the cycle meter and read as what the cycle needed a day, which was four times more. Weeks are a guide; only the cycle total is owed.

## 2026-10-28 · Retarget an open `[Verify]` issue instead of queueing releases
**Decision.** While a `[Verify]` issue is open, a newer release retargets it (title and target commit) rather than waiting for approval and filing a second issue. 0.3.2 replaced 0.3.1 in #13095.
**Why.** Kike: queueing means two validations and disturbing the maintainer twice.

## 2026-10-28 · The pace line names the cycle
**Decision.** The track page's pace row reads "Cycle: 2h 18m behind pace, 37h 54m left in 23 days" over "Week guide: 10h 06m of 12h, 1h 54m to go"; `paceLine` says "behind pace" / "ahead of pace" everywhere; the meter's tooltip says the tick is the owed hours spread over the cycle's days. Replaces the bare "behind 2h 18m" of the entry "Cycle and week lines name their scope".
**Why.** Kike read "behind 2h 18m" as the shortfall against the 12 h week, next to the week guide's "1h 54m to go"; both numbers were near each other and only one said what it measured.

## 2026-10-28 · KeyField: dead keys and clicks
**Decision.** KeyField joins a dead key (´ ` ^ ¨ ~ and the rest, `deadMarks`) to the next letter with Unicode composition (´ then a: á, ´ then Shift+E: É; ´ then space: ´; ´ then x: ´x); modifier keys keep a pending dead key. A click places the caret on the character under the pointer (`positionAt`): the line by binary search over where positions wrap (the text up to a position and the rest of its word, as word wrap lays it), then the character by measured widths; the caret glyph in the shown text is accounted for.
**Why.** Kike: accents could not be typed in the summary and a click always sent the caret to the end. Without an editable Qt text control there is no input method, so dead keys arrive as key presses of their own, and a plain Text has no positionAt.
**Alternative rejected.** An input method or a Qt text control: the marketplace review blocks editable Qt text controls.

## 2026-10-28 · KeyField lays out its own lines; the caret is a bar
**Decision.** KeyField wraps its text itself (`wrapLines`: greedy word wrap measured with `FontMetrics.advanceWidth`, a word wider than the box cut anywhere, spaces kept at the end of the line they end) and shows the lines joined by newlines with Qt's wrapping off. The caret is a 2 px bar drawn over the text at the measured place; clicks (`positionAt`) and the scrolling that keeps the caret in view read the same line table. Replaces the caret character drawn into the text, the two caret probes and the click probe of the entries "KeyField scrolls to the caret", "Fixes from the 0.3.0 review" (caret) and "KeyField: dead keys and clicks" (clicks).
**Why.** Kike: placing the caret inside a word showed a space ("Audit oría"), because the caret was a character as wide as any other. With Qt's own wrapping the field could only estimate where a character was (no positionAt on a Text, breaks inside URLs at `/`); with its own layout every position is known. A test clicks where the caret is drawn at every position of a text with a URL and gets the same position back.
**Alternative rejected.** A narrower caret character: still shifts the text; and Qt text controls stay out (marketplace review).

## 2026-10-30 · KeyField selects, copies and pastes
**Decision.** KeyField keeps a selection anchor (`selectionAnchor`, -1 for none): a press places the caret, a drag past the system drag distance selects, Shift+click and Shift+arrows extend, a double click takes the word, Ctrl+arrows move by word, Up/Down by line, Home/End to the line's ends (Ctrl for the text's). Ctrl+C or Ctrl+Insert copies through `wl-copy --type text/plain;charset=utf-8` with the text on stdin; Ctrl+X or Shift+Delete cuts. Paste asks `wl-paste --list-types` first and reads the first of the UTF-8 text type, `text/plain`, `UTF8_STRING`, `STRING`, `TEXT`, each step under the 4096-byte cap. An anchor at the caret (left by a click) is dropped on release and before any edit. Failures to create the clipboard Process are logged, no longer swallowed.
**Why.** Kike: no copy, no drag selection, paste unreliable in the forms. A live key log showed paste and copy working once wired, and a click leaving an anchor at the caret, so Enter selected the new line and the paste replaced it ("the paste goes there"). Omarchy's Super+C/V send Ctrl+Insert and Shift+Insert when a terminal is the active window. `wl-paste --type text` was rejected: it takes text/html when offered first.
**Alternative rejected.** The shell's `Ui.TextField` (a Qt Quick Controls TextField): an editable Qt text control, a marketplace blocker (`KeyField instead of Qt text controls`). Text on `wl-copy`'s command line, as the shell's own panels do: data on argv.

## 2026-10-30 · Theme accent on controls
**Decision.** Primary buttons (Start, Save, Add, Confirm) and the run toggle when on get the accent as their foreground, so fill, border and label are accent; the pace reads in the accent when 15 min or more ahead; past chart bars are the accent at 0.45 (today, this week and met weeks full accent); Recent icons, the "All sessions" link and the footer key caps are accent.
**Why.** Kike found the panel grey ("so boring"). The shell's selected color token defaults to the foreground, so `active` buttons and `ToggleSwitch` render grey on most themes. On/off still differs by alpha, not by hue alone.
**Alternative rejected.** Restyling through the theme's `selected-color` token: a user setting, not the plugin's.

## 2026-10-30 · Time boxes: a click selects, the keypad always types
**Decision.** KeyField has `selectOnFocus` (on in TimeField): a click that brings focus selects the whole text, so typing replaces it; a second click places the caret. Keypad keys that arrive as navigation (`KeypadModifier` with End, Down, PageDown, Left, Clear, Right, Home, Up, PageUp, Insert, Delete) type their digit or "."; with Shift or Ctrl they stay navigation.
**Why.** Kike: digits did nothing in a time box until NumLock was pressed twice. A click left the caret after a full "17:00" (5 of 5 characters), so every digit was refused; and the panel can be told NumLock is off while the keyboard has it on (fcitx5 runs here), which turns keypad 1 into End. Pressing NumLock twice resynced it.
**Alternative rejected.** Asking Hyprland for the real NumLock state (`hyprctl devices`) on focus: a process per focus for a key that, in these fields, is always meant as a digit.

## 2026-10-30 · Time boxes place the colon
**Decision.** While digits are typed or deleted at the end of a time box, `Model.autoColon` puts the ":" after the hour ("17" to "17:", "35" to "3:5") and drops it when a deletion leaves it last ("17:3", Backspace: "17"); a separator typed right after it is dropped. Edits elsewhere in the box are left alone.
**Why.** Kike asked for it. Tests: `tests/model.test.js` ("time boxes place and drop the colon"), `tests/qml/tst_timefield.qml`.
**Alternative rejected.** A fixed `__:__` mask: the caret would jump over the colon and "9" alone could not mean 09:00.

## 2026-10-30 · A start ahead of now on today began the day before
**Decision.** `Model.rowStartDate`: a row on today's page whose start would be ahead of now starts the day before, when the row ends now or past midnight (20:25 to now at 05:00 runs from yesterday 20:25). The row's caption says "started <day>". A row that ends later today still gets "in the future".
**Why.** Kike: "20:25 to now" at 05:00 was refused as in the future although only the day had changed. Mirrors the end before the start ending the next day.
**Alternative rejected.** Moving any future start to yesterday: 20:00 to 22:00 at 05:00 more likely means another day picked with the arrows.

## 2026-10-30 · Fixes from the 0.3.6 review
**Decision.** Reviewed blind and in parallel by gpt-6-astra (medium) and a Claude Fable agent; every finding was reproduced on the unpushed 0.3.6 before fixing. Fixed, each with a test that failed before:
- Cut removes the selection only after `wl-copy` exits 0 and if the text is unchanged (Astra). A failed copy is logged.
- "17" then Tab gave an empty box: `parseClock` reads a trailing separator as the full hour ("17:", "17h"), and a box left with no time goes back to the time it had on focus, the row with it (both). Enter leaves the caret at the end of the formatted time (Fable).
- End on a word cut by the wrap stays on its line (`caretUpstream`, also for clicks and Up/Down), and Up/Down keep the column across short lines (`preferredX`) (Astra).
- `rowStartDate` moves a start to the day before only when the segment from there is at most 16 h (05:02 to now at 05:00 is a typo, not 24 h), and an open row starting within the minute's tolerance counts 0 (Fable).
- Keypad digits only in time boxes (`keypadDigits`); the summary keeps keypad navigation with NumLock off (Fable). This narrows "Time boxes: a click selects, the keypad always types".
- Text set from outside the field (a form reload) drops the selection (`setText` marks the field's own edits) (Fable).
- A paste over a selected time is formatted at once: a deletion is a shorter text that starts the old one (Fable).
- The started day shows in the totals line under the segments, which wraps, as well as in the row's caption, which elides at 280 px (Astra).
- Week charts (`pastMuted`) show weeks under the target in the foreground at 0.45 again, apart from the current week; past days are the accent at 0.55 for contrast on light themes (Astra). This narrows "Theme accent on controls".
**Why.** Both reviews found the "17:" regression; the rest came from one each.
**Alternative rejected.** Kept as decided: the accent on the footer key caps and the Recent icons (Astra suggested neutral, as the siblings have; Kike asked for more accent: his call). `preventStealing` on the field stops a drag that starts on a text field from scrolling the panel (Fable, not checked live); selecting by drag needs it, the wheel still scrolls.

## 2026-10-30 · Chart bars are one shape
**Decision.** A bar is one `Rectangle` with `topLeftRadius` and `topRightRadius`. Replaces the rounded bar with a square patch over its lower corners in `Charts drawn with Rectangles`. `tests/render/run.sh` compares two pixels of a bar.
**Why.** Kike saw a more solid strip at the foot of the bars: the patch overlapped the bar, and two translucent shapes add up.
**Alternative rejected.** Solid children under an opacity on the parent: Qt applies opacity to each child, so the overlap stays unless the bar becomes a layer.

## 2026-11-02 · Editing the live session
**Decision.** A fourth form mode, `live`, on the running or paused session, opened by Enter or the pencil on the track page. Save is one `edit-active` call carrying times, company, draft and `--base`, the session's `editBase`: a hash of id, state, company, segments and draft, computed by the helper and read from the view. A different hash is refused and nothing is written. Heartbeat and `announced` stay out of the hash. A running session keeps its last segment open and new rows go before it; the summary can wait for the review; no Delete button (`d` on track discards). The panel returns to track when the session changes state while the form is open, as the review page does. Lifecycle state never changes on a save.
Also, from the same pass: `edit-active` keeps segments under a minute and empty ones, which the review drops; `clean_segments` no longer refuses an empty segment (it drops it, as `Model.checkRows` always did, so the IPC confirm passes); a time inside the form's minute of tolerance is stored as now and a running edit writes the heartbeat, so recovery never closes a segment ahead of its start; `checkRows` errors on a start moved past a stored end in every mode (it dropped the row silently); only an edited end marks a row `edited`; a form's late answer does not navigate once the page moved on; `prompt.since` follows the paused segment.
**Why.** Kike: a session started late could not be corrected. Without the base check a stale form accepted by the helper turned a 30 min pause into worked time, and an old paused snapshot erased 10 min of later work (both reproduced). Billing data, so a refusal beats a merge. Blind design pass by gpt-6-astra (medium) and Fable before the code.
**Alternative rejected.** Comparing the segments alone (Fable): misses a draft or company changed elsewhere. Keeping the form on a change with a Reload dialog (Astra): more UI for a rare case, and typed text is all it saves. A date picker per row (Astra): a start ahead of now already rolls to the day before. Key `i` (Astra): Enter already means edit on History and Month.

## 2026-11-04 · The week guide gives way to the cycle lead
**Decision.** `weekLive` caps the guide's hours to go by `cycleNeedByWeekEnd`: the package cycle's pace for the days after today up to Sunday (days past the cycle's end at this cycle's daily pace) less the lead by today. When the cap applies the week line leaves the guide out: "This week 8h 17m, nothing more needed to keep pace" or "This week 8h 17m, 1h 47m more keeps the cycle on pace". Behind pace the guide's own figure stays (smaller than the cycle's need, and the cycle line already says behind). Hourly cycles owe nothing, so the guide stands.
**Why.** Kike, 2026-11-04: 12h 12m ahead of pace, the week guide still asked for 3h 42m. The weekly guide is an estimate and the package hours are what is owed. A first wording kept "8h 17m of 12h, covered by the cycle lead" and Kike read the 12h as still the target.
**Alternative rejected.** The cycle's remaining hours spread evenly over its days (about 3h this week): Kike did not see why a cycle well ahead of pace should ask for more hours.

## 2026-11-10 · A paste lands only in its own edit
**Decision.** `KeyField.paste` records the field's text, caret, selection and `pasteGeneration` when it starts and drops the clipboard's answer (after the types and after the text) when any of them changed. `dropPaste` bumps the generation and stops the `wl-paste` call; it runs when the field is hidden and when its text is set from outside (`ownEdit` false: a form reloaded for another company or session). Focus is not part of the check, and the paste path (types, cap, copy, cut) is unchanged.
**Why.** HANCORE on #13941 (Low): a clipboard owner answering late, within the 2 s timeout, let a paste started in company A's form land in company B's after cancel and reopen, since the forms reuse their fields. `tests/paste/stale.qml` reproduces it on 0.3.9 ("company Blate").
**Alternative rejected.** Checking focus at completion: misses returning to the same field in another form (HANCORE's note), and Omarchy's Super+V arrives as Shift+Insert, so a focus rule risked the paste fixes of 0.3.6 for no gain.

## 2026-11-11 · Helper calls through HelperRunner, bounded ledger
**Decision.** Every helper call goes through `HelperRunner.qml`: a process per call, settled once on exit (0 answered, 1 refused, anything else or a signal a failure), failed start (`runningChanged` without `started`), a 25 s watchdog or an 8 M character output cap; a stopped process is drained (5 s at most) before the next call. At most 32 calls wait; view and heartbeat merge with one waiting anywhere, a draft with one waiting last; billing changes are never merged and a refused one is said on screen (busy toast, at most every 5 s). A merged answer is parsed once. A write that failed after starting is reported as maybe saved and followed by a view. `worklog.py` reads and writes at most 64 MB (`WORKLOG_MAX_LEDGER_MB`), refusing a save that would pass it so the file stays readable and active.json writes (pause, stop) keep working; it opens data and lock files nonblocking and refuses non-regular ones; it prints ASCII JSON; view, sessions and month scan only segments that reach their windows. Companies and periods are capped at 100. The ledger stays one JSON file read whole under the budget: atomic replace and daily backups depend on it, and 64 MB is decades of sessions.
**Why.** HANCORE's prerequisites on #13941 (2026-11-10): unbounded queue, failed launch never settled, whole-ledger reads and projections, agent files in the installed clone. The rest came from a checklist of his past reviews (`FailedToStart` in paste, copy and the lock probe, FIFO at a data path, detached toasts without a deadline, watchers loading the ledger) and from a blind Claude review that found output decoded per chunk (an accented character split at 64 KiB became U+FFFD, then saved back), exit codes ignored, the month page scanning all history, and saves able to pass the read bound.
**Alternative rejected.** An archive or a database instead of one file: more moving parts for a ledger that grows a few hundred KB a year. A focus check for stale pastes and a byte-level paste reader: both touch the paste path Kike asked to keep unchanged; the per-read UTF-8 split in paste stays pending.

## 2026-11-11 · Agent guides stay local in Omarchy plugins
**Decision.** `CLAUDE.md` and `AGENTS.md` are git-ignored and removed from the repository; `AGENTS.md` stays a one-line file because `omarchy plugin validate` refuses a symlink in the folder even when git ignores it. Rules changed in `CLAUDE.md` are also recorded here. The exception is in `~/Work/repo-docs` (layout.md, CHANGELOG under v3) for every Omarchy plugin.
**Why.** HANCORE on #13941: `omarchy plugin add` installs the whole clone, so root agent guides are installed instruction files. Kike chose to keep them local rather than move them.
**Alternative rejected.** Moving the guide to `docs/agents.md`: the repo-docs layout and every session's automatic read depend on a root `CLAUDE.md`.

## 2026-11-13 · Report summaries keep their lines
**Decision.** In the Markdown and HTML reports a summary keeps the lines it was written with, trimmed and without blank lines; each newline is a `<br>` in the table cell. The CSV keeps the summary unchanged, as before.
**Why.** Kike: summaries written as a list ("- one", "- two") came out as one run-on paragraph in the exported report, since `one_line` joined the lines and added full stops.
**Alternative rejected.** A Markdown list inside the cell: tables take no block markup, and `<br>` is the line break GFM renders in a cell.

## 2026-11-20 · Report totals are a table before VAT
**Decision.** The monthly report's totals are one sentence with the hours and a table: a row per concept (Package, Extra hours, or each terms span in a mixed cycle) with hours, rate, value at the standard rate, discount and billed amount, all before VAT, then Subtotal before VAT (with two or more rows), VAT and Total. The package and the extra hours each carry their own discount against the standard rate; `money()` gives `packageValue`, `packageDiscount`, `packageRate`, `overageValue`, `overageDiscount`, and `standardValue` is the sum of the two rounded values so the rows add up. Waived extra hours are a row billed at 0 with the whole value as discount. `reportShowDiscount` off drops the two standard-rate columns.
**Why.** Kike, 2026-11-20: the totals mixed amounts with and without VAT (only the last figure of the Total line had it) and one "Package discount" figure hid the discount on the extra hours.
**Alternative rejected.** Sentences with each amount labelled "before VAT": Kike chose the table.

## 2026-11-20 · Extra hour rate of one cycle
**Decision.** A company keeps `overageRates`, a map from cycle key to the rate its extra hours are billed at in that cycle alone (0 to 10.000, at most 600 cycles). `overage --action rate --rate N` sets it and the same call without `--rate` removes it. The cycle's figures carry `overageRate` (the rate in force), `overageRateTerms` (the terms' rate) and `overageRateSet`. Waiving still wins and keeps the rate for when the hours are billed again. The terms are untouched, so other cycles keep their rate, and the discount is always measured against the standard rate.
**Why.** Kike, 2026-11-20: his extra hours are 60 an hour, and when he bills a cycle at 50 the summary has to show that discount. Asked whether the rate belongs to the contract or to the cycle, he chose the cycle.
**Alternative rejected.** A new contract period with another extra hour rate: it changes every later cycle and a one-off discount would need a second period to undo it.

## 2026-11-22 · Switch with an accent track when on
**Decision.** The panel draws its own switch, `AccentSwitch.qml` (the same file as in `omarchy-power-saving`): size and off look of the shell's `ToggleSwitch`, solid accent track and a knob in the popup background color when on.
**Why.** Kike: the switch showed only a grey fill when on (the accent passed as `foreground` since 0.3.6 had no effect) and he wants the theme accent. The stock switch takes its on color from the theme's `selected-color`, which the generated `shell.toml` writes as the foreground hex, so no property passed from outside changes it.
**Alternative rejected.** Setting `selected-color` in the user's `shell.toml`: changes every control of the shell and only on that machine.

## 2026-11-22 · Preview switches redrawn, not recaptured
**Decision.** For the accent switch, `preview.png` keeps the earlier capture and only its on switches were redrawn in place (accent `#7aa2f7` track, `#1a1b26` knob, the capture's Tokyo Night colors, same size and position).
**Why.** Nothing else in the panel changed, and a new capture needs the old theme and the demo state again.
**Alternative rejected.** A full recapture: same picture, at the cost of a theme switch and demo setup on Kike's desktop.

## 2026-11-24 · A session billed in a chosen cycle
**Decision.** A session can carry `billIn`, the key of the cycle that bills it. Its whole worked time then counts in that cycle (`carried`, added to the first terms part with terms, so the package, the extra hours and an hourly rate are that cycle's) and in no other; a session without it is split by its dates as before. Timestamps never change: days, weeks, charts and the day list show the work where it happened, the source cycle's rows say where they are billed, and the target cycle lists them first with their date. Owed hours, fee and pace stay the terms' own. The key is dropped when the session lies inside that cycle anyway. Reports list a carried session with its true date and say how many hours came from other dates or are billed elsewhere. The form offers the cycle before, the session's own and the next; the helper takes any month key. The running session has no choice until its review.
**Why.** Kike, 2026-11-24: work on the last days of a cycle that he bills in the next one, as a gesture to the client. Asked to compare designs, he chose the session field: "just allow me to pick in what cycle the session will be billed".
**Alternative rejected.** Codex's interval allocations per session (`billingMoves`, preview, base token, acknowledgement on ended cycles; gpt-6.1-sol, medium): it moves part of a session, which nobody asked for, at four times the work. A cut date per cycle on the company: it cannot move one session. No schema version bump: the field is optional and an older helper ignores it.

## 2026-11-25 · Forms survive closing the panel
**Decision.** Opening the panel keeps the page it was closed on when that page is a form still valid: the session form (add, edit), the review while the session is still ending, the live form while the session is in the same state it was opened in, and the company and contract forms. Nothing is reloaded and the keyboard goes back to the field it was in (`Window.activeFocusItem`, recorded while open). An IPC page request and the away prompt still win; every other page opens on Track as before.
**Why.** Kike, 2026-11-25: filling past days, he clicked outside the panel to scroll a document for the summary, and on return the panel was on Track with the times and the summary lost.
**Alternative rejected.** Saving form drafts to the data files: a write per keystroke through the helper for state that only has to outlive a close, and the form component already stays loaded between opens.

## 2026-11-25 · Stale forms refused by fingerprint
**Decision.** Every form save that overwrites a record carries `--base`, the fingerprint of the record as its form loaded it, and the helper refuses it under the lock when the record differs ("The session changed elsewhere. Open it again."), nothing written: the review's confirm (`reviewBase`: session id, state, company, segments; the draft stays out, since the review saves it while typing), a session edit (`base` on every session row: the stored session), a company rename and a terms save (`base` on every company row: id, name, tag, cycle day, periods; waived cycles, cycle rates and archived stay out, since other pages change them). The live form keeps its `editBase`. On reopen, a kept review or live form whose fingerprint no longer matches the view is loaded fresh; an edit or company form stays as typed and its save is refused, so the text can still be copied. IPC confirm and add send no base.
**Why.** Codex gpt-6-astra, medium, on the forms kept across a close (2026-11-25): another monitor's panel or the command line could resume and end the session, or correct a saved session or the terms, while a form was kept; its save then put the old times or text back (two hours saved as one, reproduced). Both findings confirmed against the code.
**Alternative rejected.** Checking only in the panel on reopen: the edit form's record is not in the view, and a check outside the helper's lock still races a write from the other panel.

## 2026-11-25 · IPC target carries the company base
**Decision.** IPC `target` (the weekly guide of the terms in force) sends the cached company's `base` with its terms write, and a refusal is a toast with the helper's error, which names no company.
**Why.** Codex gpt-6-astra, medium, second pass on the stale-form fix: `target` rewrites the whole period from the panel's cached view, so terms changed by another writer just before were put back (a rate of 90 back to 50, reproduced). Confirmed against the code; older than the fix.
**Alternative rejected.** A helper action that changes only the weekly guide: more surface for a command that is rarely used, and the fingerprint already covers it.

## 2026-11-25 · Cycle chips behind a switch
**Decision.** The session form shows "Bill in a different cycle" with an `AccentSwitch`; the cycle chips (the one before, its own, the next) appear only when it is on. It starts on when the session already has a `billIn`. Turning it off clears `billIn`, so the session is billed in the cycle of its dates.
**Why.** Kike, 2026-11-25: the three chips were always on the form for a choice that is rarely made.
**Alternative rejected.** Chips always shown (the 2026-11-24 design).

## 2026-12-04 · Discard bound to the session it asked about
**Decision.** The panel's discard dialog (track page, key d, and the review's Discard) records `view.active.id` when it opens and sends it as `discard --id`. The helper compares it with the active session under the lock and refuses with field `changed` ("The session changed. Nothing was discarded."), nothing written, when another session is active or none is. The panel shows the refusal as a toast and goes to Track. The id, not `editBase` or `reviewBase`: a pause, a resume or an edit of the same session while the dialog is open must not block its discard. IPC `discard` sends no id and discards the current session, as a one-shot command has no dialog to go stale. The terms delete dialog sends the company `base` it opened on, so a period changed elsewhere since is refused (the helper's `contract` check already existed; the panel did not send it).
**Why.** Marketplace review of 0.3.13 (`d0d3cd3`), Medium: the dialog sent `discard` with no identity, so a session ended and replaced through IPC, the other monitor's panel or the command line while it was open was the one discarded. Reproduced on main (`test_discard_spares_a_session_that_replaced_its_own`, `tests/panel/run.py`).
**Alternative rejected.** Closing the dialog on every state change in the panel: it runs outside the helper's lock and misses a replacement made between two views.

## 2026-12-04 · A month key is YYYY-MM or refused
**Decision.** `parse_month_key` takes only `YYYY-MM` (four digits, a dash, two digits, a real month) and refuses anything else with field `month`. Every command that takes a cycle or month key goes through it: `overage`, `month`, `export`, cycle bounds. `test_every_accepted_write_leaves_files_readable` runs every writing command and reads the files after each one. The digits are ASCII (`[0-9]`, never `\d`, which in Python takes any Unicode digit, as `int()` does) in the parser, `clean_bill_in` and the load checks of `waived`, `overageRates` and `billIn`: a fullwidth `２０２６-１１` was accepted, stored as typed and matched no cycle, so a waiver reported success and billed nothing differently (second Codex review of `f1ade43`, finding 5, Low). Dates go through `fromisoformat`, which refuses non-ASCII digits; week keys become a date and are never stored.
**Why.** Codex review, high effort, of `fix/discard-bound-to-session` at `7f5e496` (finding 5, Medium, reproduced): the parser read each part as a number, so `overage --month 2026-1` was accepted and stored as typed, and the load check (which wants `YYYY-MM`) then refused the whole ledger on the next call. The panel always sends the stored form; the command line did not.
**Alternative rejected.** Storing the canonical form of what was typed: keys are compared as text (`waived`, `overageRates`, `billIn`), so `month --month 2026-1` would still look up a key that matches nothing. Refusing in the parser fixes every caller at once and agrees with the load check and `clean_bill_in`.

## 2026-12-04 · The review's Discard asks about the reviewed session
**Decision.** The review page records `reviewId`, the id of the session it loaded, and its Discard sends that id; the track page's dialog keeps the id of the current session when it opens. A dialog with no id sends nothing and shows the "changed" toast, since `discard` without `--id` discards whatever is active. A review whose session is no longer the active one (another ending session in the view) goes to Track.
**Why.** Codex review, high effort, of `7f5e496` (finding 1, Medium, reproduced): the review's Discard took `view.active.id` when its dialog opened, while the form still showed the session loaded by `go("review")`. When the reviewed session was confirmed elsewhere and another one ended before the next view, the state stayed `ending`, the review was not reloaded, and Discard named and removed the new session.
**Alternative rejected.** Reloading the review with the new session in place: the form would swap under typed text without the user noticing which session it is now.

## 2026-12-04 · A session delete carries the row's base
**Decision.** The three delete dialogs (edit form, history row, month row) record the `base` of the row they opened on and send it as `delete --base`; `cmd_delete` compares it with `session_base` under the lock and refuses with the other forms' message ("The session changed elsewhere. Open it again."), nothing written. The panel shows the refusal as a toast and reloads the page. A dialog with no session id sends nothing. `delete --id` without `--base` still deletes, as `update` without `--base` still saves: the helper's command line keeps working without a fingerprint, and every panel path sends one.
**Why.** Codex review, high effort, of `7f5e496` (finding 2, Medium, reproduced): delete sent only the id, so a correction saved elsewhere after the dialog opened was deleted with the record.
**Alternative rejected.** Making `--base` required on `delete`: no other command requires it, and a one-shot delete from a terminal has no dialog to go stale.

## 2026-12-04 · The review's autosave and Back act on the reviewed session
**Decision.** The review's one-second draft autosave and its "Back to work" send `--id`, the `reviewId` recorded when the review loaded. `cmd_draft` and `cmd_back` compare it with the active session under the lock and refuse with field `changed` ("The session changed. The summary was not saved.", "The session changed. Nothing was reopened."), nothing written; the panel shows the refusal as a toast and a refused autosave leaves the review for Track. A pending autosave is sent at once when the review is left (Esc, Track, any page), loaded again, the panel closes or the review goes back to work, while the view still holds the reviewed session; a review loaded again keeps the text it sent. It is dropped only when its session is gone: replaced by another one, confirmed (the confirm carries the summary) or discarded. Without `--id` both commands act on the current session, as IPC and the command line expect. Two panels on the same session (two monitors): the last draft written wins, and a kept review that reopens takes the stored draft when it differs from `reviewDraft`, the draft this panel last loaded or saw stored as its own text (compared as the view's JSON). A save moves `reviewDraft` only when the stored draft it returns is the text this panel sent (`draftIs`: same summary, same tags split and trimmed as the helper does); `HelperRunner` merges a waiting draft with the next one and answers every merged caller with the last one's result, so the panel whose text was not written keeps its old marker and takes the stored draft on reopen. A text the helper cut (over 2000 characters, over 10 tags or 32 characters a tag) also leaves the marker, and the reopen shows the stored cut text. Only one panel is open at a time (a click outside closes it), so a stored draft that differs was typed on the other monitor after this panel's last write and is the newer text; the reopened panel shows it before anything is typed over it.
**Why.** Codex review, high effort, of `7f5e496` (finding 3, Medium, reproduced): the autosave carried no identity, so with A's review open and A confirmed and B ended elsewhere before the view refreshed, A's summary and tags landed on B, and an IPC confirm could then save them. Back likewise reopened whichever session was ending. Second Codex review of `f1ade43` (finding 2, Medium, reproduced): dropping the autosave on every exit lost text typed less than a second before Esc, which leaves the review for Track without Back.
**Alternative rejected.** A draft revision checked by the helper: the draft queue merges a waiting draft with the next one, so a revision taken when the first was queued refuses the panel's own later write, and fixing that means changing `HelperRunner`. A content fingerprint sent from QML: Qt has no SHA-256 and the helper normalises tags, so the two sides would have to agree on an encoding. The reopen check covers the only way an older draft can be typed over a newer one; the residual is a reopen within the few milliseconds the other panel's last draft is still queued. Second Codex review of `f1ade43` (finding 4, Medium, reproduced): the marker took whatever the merged answer stored, so the older panel counted the newer text as its own, kept its stale editor on reopen and wrote it over the newer draft after the queue had drained. Keeping drafts of two panels apart in `HelperRunner` was not needed: the marker rule alone is enough.

## 2026-12-04 · Away answers name the pause they answer
**Decision.** The away prompt records the session id and the pause's identity (`id`, `pause`, the view's `active.pause`) when it is built. The identity is `pauseId` in `active.json`, a random token the helper writes on every transition into paused (`start_pause`: pause, Back from the review, the restart pause) and removes when the session leaves paused; an `active.json` without it (written before 0.3.14) falls back to the paused segment's start, the identity prompts carried before, and is never refused for lacking it. Its four answers (Resume, Count as work, Stay paused, End) send them as `--id` and `--pause`; `check_pause` in the helper compares them under the lock and refuses with field `changed` ("The pause changed. Nothing was done."), nothing written, when another session is active, the session is not paused or another pause is in force (it was resumed or counted as work and paused again). After any failed answer (that refusal, another refusal such as an overlap with a saved session, a helper stopped at its deadline, a full queue) the service shows the error as a toast (run() already toasts a full queue), reads the view again and keeps the prompt shown while its pause is still the automatic pause in force, else rebuilds it for the pause in force or leaves none; the panel stays on the prompt or goes to Track. Every exit from the away page that is not an answer the helper agreed to (a failure, a prompt dropped by the service, a state change) goes to Track without the track page's `announce`, so an automatic pause is never marked seen by a failure. The clock drops a prompt whose pause is no longer the one in force and asks again; an edit of the paused segment's times keeps the token, so it still moves the prompt, and another pause never inherits it. Stay paused goes to Track only after the helper agreed, and the track page's own `announce` names the pause of the view it showed. `resume`, `unpause`, `stop` and `announce` without `--id` or `--pause` act on the current session: IPC (`omarchy-shell worklog resume`, `stop`, `toggle`), the pill and the command line are one-shot commands.
**Why.** Codex review, high effort, of `7f5e496` (finding 4, Medium, reproduced): the prompt stored reason, duration and end time only and the answers were bare commands, so with A's prompt open and paused B current, "Count as work" turned B's 50 minutes away into work and Resume resumed B. A bare `announce` from the track page could likewise mark B's automatic pause as seen, and B was never asked about. Second Codex review of `f1ade43` (finding 3, Medium, reproduced): only a `changed` refusal rebuilt the prompt, so Count as work refused for an overlap left no prompt, the panel went to Track, its `announce` marked the pause seen and it was never asked about again.
Second Codex review of `f1ade43` (finding 1, Medium, reproduced): the segment start alone was not unique, since Count as work reopens the paused segment with its start, so after pause, Count as work and a later pause the first prompt's Count as work was accepted for the second pause and turned an unconfirmed absence into work.
**Alternative rejected.** The pause end (`lastEnd`) alone: an edit of the paused segment's end is meant to move the prompt (2026-11-02), and it would refuse that. The segment start plus the stored end, which needs no new field: times are stored to the second and the start of a pause is clamped to its segment's start, so two pauses of one reopened segment can carry the same pair (within one second, or both clamped to the start), and an edit of the end would change the identity, so the service would have to work out which edits moved its own prompt from the `edit-active` answers. A fingerprint of the whole session: a heartbeat or draft change would refuse an answer about the same pause.

## 2026-12-10 · Reopen continues the record and merges at confirm
**Decision.** Reopen starts a normal running session with a new id that holds only the new time, plus `continues`, the id of the record it continues (a top-level key of `active.json`). The record stays in `worklog.json` untouched while the continuation runs. Confirm merges the new segments into the record (its previous `stop` end becomes `manual`, the gap stays as a pause, `createdAt` kept, summary, tags, company and `billIn` applied as `update` applies them); discard drops only the new part; a record deleted meanwhile makes an ordinary new record. The merge stores the continuation's id on the record (`merged`, optional, the last 5 kept); a retried confirm, or `recover` in any state, whose active continuation is on its record's list only removes `active.json`, before the review base is checked. A row on the record's own segments is refused as an overlap. A continuation's `reviewBase` includes the record's `session_base` (or its absence), so a review loaded before the record was corrected or deleted elsewhere is refused with the usual stale message. After a refusal for the 3 hour confirmation, the panel reads the view again and opens the dialog only on the same record with the same base; anything else is a toast. The bar pill and the live card show the same time (`liveSec`: the new time plus the record's). While a continuation of a record with `billIn` runs, its new time counts in the cycle of its dates and moves to the record's cycle at confirm, as any running session has no cycle choice until its review. The target is the record whose last segment ends latest, never the last array element (`save_log` sorts by first start). The panel sends the id and `session_base` it showed and the helper refuses another (field `changed`). A record that ended more than 3 hours ago (`REOPEN_ASK_SEC`) needs `--confirmed`, which only the panel's dialog sends; IPC `reopen` is refused with a toast.
**Why.** Kike asked for a way back into a session ended by mistake or left for a few minutes. The record staying in the ledger keeps every figure right during the continuation (week, cycle and day count the record from the ledger and only the new time from the live session), keeps the billing data safe if the continuation is discarded or the shell dies, and leaves every live command (pause, resume, edit-active, the away prompt) unchanged. A new id keeps the confirm-retry rule (an active id already in the ledger means the confirm was written) and every stale-dialog check (`--id` of the live session) working as before. The 3 hour confirmation is Kike's choice, after a Codex design opinion: within a few hours a reopen is the common correction, later it is more likely a mistake that would turn an evening into one long session.
Codex review of `26ffa5a` (high, reproduced): matching segment times as proof of a merge dropped the new hour when a review row equalled an old segment, and billed an edited confirm twice after a cut; the review base ignored the record, so a stale review overwrote a correction; the panel's retry after the confirmation refusal could reopen a newer record without a click.
**Alternative rejected.** Moving the record out of the ledger into `active.json` while it runs: Segment times as the merge marker: the review edits them, so they prove nothing. the cycle and week figures would drop and come back, a crash or a discard would lose a confirmed record, and every live command would have to know about the old segments. Reusing the record's id for the live session: a confirm retried after a cut could not tell a merged continuation from a confirmed one, and the confirm path that skips ids already in the ledger would drop the new time.

## 2026-12-10 · Reopen counts the time since as work unless told otherwise
**Decision.** `reopen` takes `--gap work|pause`, default `work`, anything else refused (field `gap`). `work`: the new open segment starts at the record's last end, and confirm joins a first segment that starts there into the record's last segment (one segment, no gap). `pause`: the new segment starts now and the gap stays as a pause (`manual`), the earlier behaviour. The 3 hour rule holds for both. Pressing Reopen in the panel (button or `r`) always opens a page in the away page's look: when the session ended and how long ago, "Count it as work" (`c`, gap `work`), "Resume now" (`r`, gap `pause`), Esc back. Both answers send the id and base of the `reopenable` the page opened on, with `--confirmed`; a session that ended under 60 seconds ago reopens at once with `work`. The ConfirmDialog path and the retry after a `confirm` refusal are gone. IPC `reopen` stays bare: gap `work`, unconfirmed, refused past 3 hours. A running continuation reads as the same session: "Since" and the header show the record's start, the clock its worked time plus the new time, and Track's Recent leaves the record out while the continuation is active (History and Month keep it).
**Why.** Kike, 2026-12-10, after trying the first version: a reopened session must read as the same session, opened at its original start and still running, and the time between its end and the reopen must not become a gap unless he says so. He asked for the question the away prompt asks on return.
**Alternative rejected.** Keeping the gap as a pause by default: it splits one working stretch into two and loses the minutes he spent on the work before pressing Reopen. Asking only past 3 hours: the gap matters at any length, so the panel asks every time except under a minute.

## 2026-12-23 · Display name Hours Worked
**Decision.** The display name goes from Freelance Worklog to Hours Worked in 0.3.15, and the manifest description becomes one short sentence. Only the display name changes: the plugin id `io.github.selfcrypto.worklog`, the IPC target `worklog`, the settings keys, the data and report folders and the repo name stay. Replaces `Display name Freelance Worklog` (2026-10-28).
**Why.** Kike's choice. "Freelance" excluded employees and "Worklog" is not a search term. The marketplace stats showed few page views (152 in 56 days) with a normal rate of install-command copies. "Hours Worked" is the wording of payslips and invoices, and no plugin in the catalog of 2026-12-22 has that name.
**Alternative rejected.** "Time Tracker" (two plugins already have it, and it is too close to the Screen Time ones) and "Work Hours" (reads as a schedule).

## 2026-12-23 · A joined extension under a minute is kept
**Decision.** In a reopened session, the first segment joins the record when it starts where the record ended, whatever its length; any other segment under a minute is left out. `confirm_continuation` joins before it filters, and `checkRows` applies the same rule with the record's end (`active.continues.end` in the view, `joinEnd` in the form). The form's totals line says how many segments are left out. A review with nothing but separate short segments stays an error in the form, as for any session.
**Why.** Codex review of 0.3.15 (Low, reproduced): 30 seconds counted as work were dropped at confirm. The form filtered the row before the helper saw it, so the fix in the helper alone did not reach the panel.
**Alternative rejected.** The form sending every row and the helper filtering: the totals on the page would count time the helper drops.

## 2026-12-23 · An edit of a continued record reaches the live session
**Decision.** `update` on the record the live session continues also writes the edited values to that session, in the same command (`carry_edit`): `draft.summary`, `draft.tags`, the session's company and, with it, the current company, as `edit-active` does. Only the fields the edit changes are carried, since the edit form sends every field and a summary it left alone must not replace one written on the live session. The latest change wins in both directions. `billIn` is not carried: the continuation holds none, and the view and confirm read the record's. The view carries `draftBase`, the fingerprint of the continued record's summary and tags; the review's autosave sends it (`draft --base`) and is refused with field `changed` when it differs, and a review loaded again with pending text drops that text when it differs. A record deleted meanwhile refuses no draft. A draft without `--base` is saved as before.
**Why.** Marketplace review of 0.3.15 (`abaa020`), reproduced: reopen copies the summary, tags and company, and the review base matches the record as it is when the review loads, so an edit made before that was overwritten at confirm with the copies from the reopen. The propagated draft alone was not enough: a review loaded before the edit could autosave its older text over it.
**Alternative rejected.** Asking the user to resolve the conflict at the review: one more page for a case where the last change is known. `reviewBase` on the autosave: it holds the state and the times, so text typed in a review would be lost when the session goes back to work elsewhere, which the 2026-12-04 decision saves.

## 2026-12-23 · Queued drafts merge only on the same session and base
**Decision.** The queue key of a draft (`Model.queueKey`) holds its `--id` and `--base`, and `HelperRunner` replaces the draft waiting last only when the keys are equal. Drafts typed on another session or another `draftBase` are calls of their own, each with its own answer.
**Why.** Codex review of `26b6986` (Medium, reproduced with the real runner): with a base on the draft the helper can refuse one, and a stale draft of one panel took the place of the other panel's valid draft waiting in the queue. Both were answered "changed" and the valid text was never saved.
**Alternative rejected.** No merging of drafts: a held helper would pile one call per second of typing.

## 2026-12-23 · A continuation reconciles with its record on load
**Decision.** Replaces the one-shot carry of `An edit of a continued record reaches the live session` (same day); its other rules stay (only the changed fields, the latest change wins, `billIn` read from the record, `draftBase` on the autosave). `active.json` holds `continuesSeen`, the record's summary, tags and company at the last sync, written at reopen. `sync_continued` compares them with the record: a value that differs goes to the draft, or to the session's company and the current company, and `continuesSeen` moves on. It runs in memory on every load and again in `update` after the record changed. A command that writes `active.json` saves it, a view writes nothing. Without `continuesSeen` (reopened by 0.3.15) the session counts as in sync with the record as it is now. A continuation already merged into its record is left alone. The ledger is still written before `active.json`.
**Why.** Codex review of `26b6986` (Medium, reproduced by fault injection): an update cut between the two writes left the edited record next to the old draft and company, and the next confirm undid the edit.
**Alternative rejected.** Writing `active.json` first: a cut would leave the session edited and the record not, and a confirm needs the ledger first. Comparing the draft with the record: it cannot tell an old copy from a summary written on the live session. Dropping `draftBase` now that the sync exists: the sync brings the edit to the draft, and a review loaded before it would still autosave its older text over it.

## 2026-12-23 · The draft base is an edit count kept on the session
**Decision.** `draft_base` is a fingerprint of the continuation's record id and `continuesRev`, a count in `active.json` that `sync_continued` raises each time the record's summary or tags differ from `continuesSeen`. It no longer reads the record, so it is the same after the record is deleted. `cmd_delete` writes `active.json` before it removes the record a live session continues.
**Why.** Marketplace review of 0.3.16 (Medium): with the base read from the record, deleting the record returned no base and an autosave from a review loaded before an edit was accepted over the edited draft. Codex pass on the fix (reproduced): a base made of the text accepted the old review again once a second edit restored the old text, and a delete after an update cut between the two files removed the only copy of the edit.
**Alternative rejected.** A fingerprint of `continuesSeen`: content, so an edit back to the old values looks like no edit. Keeping a tombstone of the deleted record: more state for the same result.
