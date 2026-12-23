# Map

## I want to change…

| What | Where | Also moves |
|---|---|---|
| A state transition (start, pause, stop, confirm…) | `worklog.py` (`cmd_*`, `MUTATING`) | `Service.qml` action function, `tests/test_worklog.py` |
| What pauses automatically, and the return prompt | `Service.qml` (lock probe, `armIdle`, `idleChanged`, tick, `checkReturn`, `promptCurrent`, `promptRun`); helper `check_pause`, `pause_id`, `start_pause`, `end_pause` (`pauseId`) | `Panel.qml` away page, `answerAway` |
| Week, cycle, trend or money figures | `worklog.py` (`build_view`, `week_figures`, `cycle_figures`, `cycle_parts`, `money`) | `Model.js` (`weekLive`, `cycleLive`, `money`), the three test files |
| Billing cycles (anchor day, keys, labels) | `worklog.py` (`cycle_bounds`, `cycle_of`, `cycle_label`) | `Model.js` (`cycleBounds`, `cycleOf`, `cycleLabel`) must agree, both tested |
| Companies, contract periods, extra hours | `worklog.py` (`cmd_company`, `cmd_contract`, `cmd_overage`, `clean_terms`, `terms_on`) | `Model.js` (`checkTerms`, `checkCycleRate`, `discountLine`, `extraDiscountLine`), `Panel.qml` companies page and `MoneyBlock` (Waive, the cycle's Rate form), `Service.qml` (`overage`, `overageRate`), `tests/test_companies.py` |
| The month page | `worklog.py` (`cmd_month`), `Panel.qml` (`openMonth`, `loadMonth`, `monthRows`, month column) | `Model.js` (`cycleDaySeries`, `cycleWeekSeries`, `sessionTip`) |
| A line of text in the panel | `Panel.qml`, formatting in `Model.js` (`weekLine`, `paceLine`, `cycleLeftLine`, `weekGuideLine`, `moneySummary`, `fmt*`) | `tests/model.test.js` |
| A chart | `WeekChart.qml` (`markers`, `thinning`); series in `Model.js` (`daySeries`, `weekSeries`, `cycleDaySeries`, `cycleWeekSeries`) | |
| The review or add/edit form | `SessionEditor.qml`, `TimeField.qml`; checks in `Model.js` (`checkRows`, `droppedLine`, `rowStartDate`, `rowsFromSegments`, `rowNextMinute`) | `worklog.py` (`clean_segments`) must agree |
| Reopening the last session (`continues`) | `worklog.py` (`cmd_reopen`, `newest_session`, `reopen_target`, `confirm_continuation`, `merged_into`, `sync_continued`, `copied_fields`, `active.continuesSeen`, `review_base`, `draft_base`, `cmd_recover`, `build_view` `reopenable`, `active.continues`, record `merged`) | `Service.qml` (`reopen`, IPC `reopen`), `Panel.qml` (`askReopen`, `answerReopen`, `sendReopen`, page `reopen`, `reopenShown`, `go` passes the record's end to the form's `joinEnd`, `canReopen`, `continues`, `shownSince`, `trackRecent`, `liveSec`), `Model.js` (`whenShort`, `reopenLabel`, `reopenAgoSec`, `reopenEndedLine`, `recentShown`, `continuesLine`) |
| Editing the running or paused session | `Panel.qml` (`editLive`, `submitEditor`, `onSessionStateChanged`), `SessionEditor.qml` (mode `live`, `liveState`, `mustRunOn`), `Service.qml` (`editActive`) | `worklog.py` (`cmd_edit_active`, `edit_base`) |
| A panel page or key | `Panel.qml` (`go`, `pressEscape`, `keyCatcher` `Keys.onPressed`, page columns) | `footerKeys` (the fixed footer), `hero` |
| The bar pill | `Panel.qml` (`WidgetButton`, `pillLabel`, `liveSec`) | |
| An IPC call | `Service.qml` (`IpcHandler`, target `worklog`) | `README.md` |
| A setting (UI preferences only; terms live in the data) | `Service.qml` (properties under settings, `configJson`), `manifest.json` (defaults, schema) | `worklog.py` (`DEFAULT_CONFIG`, `config_from`) when the helper uses it |
| Report format or language | `worklog.py` (`TEXT`, `month_report`, `week_report`, `render_markdown`, `render_html`, `write_csv`) | export tests in `tests/test_worklog.py` and `tests/test_companies.py` |
| The cycle that bills a session (`billIn`) | `worklog.py` (`carried`, `clean_bill_in`, `set_bill_in`, `cycle_figures` `carry`, `cmd_month` `carried`, `export_rows` `carried`, `row_parts`) | `SessionEditor.qml` (`billIn`, `billChoices`), `Model.js` (`billChoices`, `carriedLine`), `Panel.qml` (`billedIn`, `monthRows`), `Service.qml` (`--bill-in`) |
| The data schema | `worklog.py` (`Store`, `company_problem`, `session_problem`, `_migrate`) | `docs/decisions.md` (v2 entries), a migration in `Store._migrate` |

## Files

| File | What it is for |
|---|---|
| `manifest.json` | Plugin manifest: service + bar widget, defaults, settings schema |
| `CHANGELOG.md` | Changes per release, newest first; a release adds its entry with the manifest version |
| `Service.qml` | Owner of state, helper calls (`run`, `handle`), automatic pauses, IPC, toasts |
| `HelperRunner.qml` | Helper calls one at a time: a process per call, bounded queue (view and heartbeat merge, a draft merges at the end with one of the same session and base, `Model.queueKey`), each call settled once on exit, failed start, deadline or output cap, a stopped process drained before the next |
| `Panel.qml` | Bar pill and the panel: track, away, review, editor, history, month and companies pages; `MoneyBlock`, `CompanyChips` |
| `AccentSwitch.qml` | On/off switch of the track page: stock size, accent track when on |
| `SessionEditor.qml` | Summary, tags, segment rows with live totals; review, edit, live and new modes |
| `TimeField.qml` | HH:MM field whose text is not bound to its minutes; selected by a focusing click, places the ":" as digits are typed (`Model.autoColon`) |
| `KeyField.qml` | Text field without an editable Qt text control: plain Text with its own line layout (`wrapLines`), a caret bar, clicks by measured widths, selection (drag, Shift+keys, double click), dead keys, `keypadDigits` (time boxes), copy and cut through `wl-copy` stdin, paste capped at 4096 bytes and bound to its edit (`pasteGeneration`, `dropPaste`) |
| `WeekChart.qml` | Column chart of Rectangles with an optional dashed target line and dashed markers |
| `Model.js` | Pure helpers shared by the QML |
| `worklog.py` | Data helper: storage, lifecycle, aggregation, exports |
| `preview.png` | Marketplace image, 1920×960: name and three lines left, three real panel captures fanned right (`docs/runbooks/preview.md`) |

## IPC (`omarchy-shell worklog <call>`)

| Call | Does |
|---|---|
| `start`, `startWith <note>` | Start (or resume when paused) |
| `pause`, `resume`, `toggle`, `stop` | Session control; `stop` opens the review page |
| `confirm`, `discard` | `confirm` only while a session waits for review, with the saved draft; `discard` the current session in any state |
| `reopen` | Continue the session that ended last, when idle, the time since it ended counted as work; one that ended more than 3 hours ago is refused with a toast (the panel asks first) |
| `startFor <company>`, `useCompany <company>` | Start for, or switch to, a company by id, name or tag |
| `company`, `companies` | The current company; all of them as JSON |
| `status`, `week`, `month` | JSON status (with company and cycle); one-line week and cycle summaries |
| `target <hours>` | Weekly guide of the current company's terms in force today |
| `exportWeek`, `exportMonth`, `exportPeriod <week\|month> <key>`, `exportFor <kind> <key> <company\|all>` | Reports to `exportDir` |
| `refresh`, `probe` | Re-read the data; lock and idle detection state |

## Helper commands (`python3 -I worklog.py <cmd>`)

`view`, `start`, `reopen`, `pause`, `resume`, `unpause`, `stop`, `back`, `draft`, `edit-active`, `confirm`,
`discard`, `heartbeat`, `recover`, `announce`, `add`, `update`, `delete`, `company`, `contract`,
`overage`, `sessions`, `month`, `export`. Every call takes `--config <json>` (report settings and the
v1 terms under `legacy`); `confirm`, `add` and `update` take `--bill-in <cycle key>` ("" for the cycle of the session's dates). `draft`, `back` and `discard` take `--id <session>` and refuse another session; `draft` takes `--base <draftBase>` and refuses when the continued record's summary or tags were edited since; `resume`, `unpause`, `stop` and `announce` take `--id` and `--pause <paused segment start>` and refuse another session or pause (field `changed`). `reopen` takes `--id` and `--base` (the record offered, field `changed` when it moved on), `--gap work|pause` (default `work`: the new time starts at the record's end) and `--confirmed` (needed past 3 hours, field `confirm`). The shell sends the whole list as JSON on stdin (`worklog.py --stdin`, `stdin_argv`); test hooks `WORKLOG_DATA_DIR`, `WORKLOG_NOW`, `WORKLOG_TZ`.

## Tests

| File | Covers |
|---|---|
| `tests/test_worklog.py` | Lifecycle, reopening the last session (merged at confirm, retried confirm, recover, its record edited or deleted meanwhile, an edit cut between the two files), editing the live session (stale forms refused, also stale reviews and session edits), recovery, midnight/DST, week/month/money, validation, overlaps, history, backups, corrupt or malformed files, concurrency, exports clipped to the period |
| `tests/test_companies.py` | v1 migration, cycles (anchor days, short months), terms in force, mid-cycle proration, past cycles unchanged by new terms, hourly and mixed, company scoping, archive rules, stale company and terms forms refused, validation, extra hours billed or waived, sessions billed in a chosen cycle, reports (MD, CSV, HTML, es) |
| `tests/model.test.js` | Formatting, live totals, pace and money (prorated, hourly, mixed, extra hours), cycles (same cases as the helper), month page series, terms check, chart series, clock parsing, editor rows |
| `tests/qml/tst_timefield.qml`, `tests/qml/tst_keyfield.qml` | Typing over a time keeps what is typed; KeyField typing, editing, limits, keys passed on, caret kept in view, dead keys, clicks placing the caret |
| `tests/render/` | `run.sh` renders SessionEditor and WeekChart under `qs` (the shell's Commons and Ui linked in) at 280 and 400 px, dark and light, with long text, for a confirmed and a running session; fails on anything past the edges or a bar in two tones (`magick`), saves PNGs. The live cases drive the form (running row stays last and open, no summary needed) |
| `tests/panel/` | `run.py` runs `Panel.qml` under `qs` offscreen (a FloatingWindow stand-in for KeyboardPanel, a fake service fed views from the real helper): a form kept as typed across a close with the keyboard back in its field, a review whose session moved on reopens fresh, saves send the fingerprint their form loaded, a discard sends the id of the session its dialog asked about, a review replaced by another ending session leaves for Track, the three delete dialogs send their row's base, the review's autosave and Back send its session id (a pending autosave sent when the review is left with Esc or closed, dropped once its session is gone), a kept review takes a newer draft, the away answers send the prompt shown, the reopen page's answers send the record it showed with their gap (Esc nothing, under a minute no page), Recent leaves out a continued record, a review whose record was edited since is refused and opens again with the edit; then the real `Service.qml` with its helper calls intercepted: away answers carry the prompt's session and pause, a refusal rebuilds the prompt, IPC resume stays bare; then the real Panel on the real Service: a failed away answer keeps the prompt and announces nothing, two panels whose queued drafts merged |
| `tests/helper/` | `run.sh` runs HelperRunner under `qs` with sh one-liners: failed start then a normal call, a deadline with the stopped process drained, a full queue refused in order, merged reads, heartbeats and drafts, output past the cap and a large answer kept whole |
| `tests/paste/` | `run.sh` runs KeyField under `qs` against a fake 8 MB `wl-paste` that offers text/html first (`bin/`): the UTF-8 text type is asked for, the copy stops early, 4096 bytes kept; a fake `wl-copy` gets a copy on stdin only, and a cut whose copy fails keeps the text; `stale.qml` with a slow `wl-paste` (`WLPASTE_DELAY`): a late paste is dropped after a form reload, an edit or a closed form; `failstart.qml` with no `timeout` on PATH: paste and copy settle and the field stays free |
