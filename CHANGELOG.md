# Changelog

Newest first. Dates are release dates.

## 0.3.17 · 2026-12-23

- A review opened before an edit of the reopened session's earlier entry stays refused after that entry is deleted, and after a second edit puts the old text back

## 0.3.16 · 2026-12-23

- Editing a session while it is reopened keeps the edit: its new summary, tags and company also go to the running session, so confirming the review no longer puts the old ones back
- The autosave of a review opened before that edit is refused, and the review opened again shows the edited text
- With two panels, a review text that is refused no longer takes a valid one down with it

## 0.3.15 · 2026-12-23

- The plugin is called Hours Worked. The plugin id, the `worklog` commands, the settings and the data folder are the same
- Reopen the session that ended last ("Reopen" on the track page, key `r`, `omarchy-shell worklog reopen`). The panel asks whether the time since it ended counts as work or stays as a pause; under a minute it reopens at once and counts it. The new time is added to the same session at confirm, and discard drops only the new time
- A reopened session shows its first start and its whole time on the panel and the pill
- `omarchy-shell worklog reopen` counts the time since as work and is refused when the session ended more than 3 hours ago
- A record corrected or deleted elsewhere since the panel showed it is not reopened, and a review loaded before the correction is refused
- "Add time" on the track page is no longer cut off while a session runs

## 0.3.14 · 2026-12-04

- A confirmation acts only on what it showed. Discard (track page and review), deleting a session, the review's autosave and Back, and the four answers of the away prompt carry the identity of the session, record or pause they were opened on; the helper checks it under its write lock and refuses when it changed elsewhere, with nothing written
- Text typed in the review is sent before leaving it, Esc included
- A refused away answer keeps its prompt, so an automatic pause is always asked about
- With two panels, the older one takes the newer stored draft on reopen
- Month keys must be `YYYY-MM` in ASCII digits; another form was accepted and made the ledger unreadable

## 0.3.13 · 2026-11-25

- A session can be billed in another cycle: "Bill in a different cycle" in the session form shows the cycle before, its own and the next. Its hours count in that cycle's package or extra hours; days, weeks and charts keep the true dates. The month page marks these sessions and lists the carried ones first; reports keep the true date and say how many hours are carried
- A form left open (add or edit a session, the review, the running session, a company, terms) is still there as typed when the panel opens again, with the keyboard in the field it was in
- A save over a session, review or company changed elsewhere since the form loaded (another monitor's panel, the command line) is refused and nothing is written. IPC `target` is covered too

## 0.3.12 · 2026-11-22

- The run switch has an accent track when on (`AccentSwitch.qml`)
- A cycle can bill its extra hours at its own rate (Rate on the month page), the terms unchanged
- Report totals are a table: Package and Extra hours with hours, rate, value at the standard rate, discount and amount before VAT, then Subtotal, VAT and Total
- Reports keep a summary's line breaks

## 0.3.11 · 2026-11-11

- Every helper call runs through `HelperRunner.qml`: one process per call, settled once on exit, failed start, deadline or output cap, with a bounded queue
- The helper reads and writes at most 64 MB of ledger (`WORKLOG_MAX_LEDGER_MB`), refuses FIFOs at its data paths and scans only the weeks and cycles a view shows
- `CLAUDE.md` and `AGENTS.md` are no longer in the repository

## 0.3.10 · 2026-11-10

- A paste lands only in the edit it was asked for: a late clipboard answer is dropped when the field changed, was reloaded or was hidden

## 0.3.9 · 2026-11-04

- The week guide's hours to go are capped by what keeps the package cycle on pace to Sunday

## 0.3.8 · 2026-11-02

- The running or paused session can be edited (Enter or the pencil on the track page): times, summary, tags and company in one write

## 0.3.7 · 2026-10-30

- Chart bars are one shape with one tone

## 0.3.6 · 2026-10-30

- Text fields select, copy, cut and paste, and move by word and line; time boxes take keypad digits and add the colon as you type

## 0.3.5 · 2026-10-28

- Text fields draw the caret as a bar over the text

## 0.3.4 · 2026-10-28

- Text fields take accents typed with dead keys and place the caret where clicked

## 0.3.1 to 0.3.3 · 2026-10-28

- Cycle and week lines say what they measure; the session form shows its day, +N days and pause reasons

## 0.3.0 · 2026-10-28

- Panel redesign in the language of the Power Saving and WireGuard panels: fixed header and key hints, track, month, history and companies pages

## 0.2.1 · 2026-10-28

- Helper arguments go as JSON on stdin; refusals and notifications carry no company names, tags or file names

## 0.2.0 · 2026-10-28

- Companies, contract terms from any date (prorated), billing cycles from any day, a month page, extra hours billed or waived, reports in Markdown, CSV and HTML

## 0.1.0 · 2026-10-27

- Timer with automatic pauses and a prompt on return, end-of-session review, untracked time added afterwards, history, week and month figures
