# Status journal

Dated entries moved out of `docs/status.md`, newest first. Not a session read.

- **2026-11-04.** 0.3.9: the week guide's hours to go are capped by what keeps the package cycle on pace to Sunday. The guide's figure is then left out. A lead that covers the week reads "This week 8h 17m, nothing more needed to keep pace", a smaller one "1h 47m more keeps the cycle on pace". Behind pace and hourly cycles keep the guide's own figure.
- **2026-11-02.** 0.3.8: the running or paused session can be edited (Enter or the pencil on the track page): times, summary, tags, company, in one write. A form opened before the session changed is refused. A start moved past its stored end is an error in every form (it used to drop the segment). Add segment starts on the first free minute. Pause reasons survive an edited start.
- **2026-10-30.** 0.3.7: chart bars are one shape, so a translucent bar has one tone; the render check compares two pixels of a bar.
- **2026-10-28.** 0.3.5: text fields draw the caret as a bar over the text (it used to be a character that pushed the text apart) and lay out their lines themselves.
- **2026-10-28.** 0.3.4: text fields take accents typed with dead keys (´ then a: á) and place the caret where clicked.
- **2026-10-28.** 0.3.3: the pace line starts with "Cycle:" and says "behind pace", matching "Week guide:" under it.
- **2026-10-28.** 0.3.2: the cycle line says what the cycle still owes and in how many days; the week line is named the week guide, without a per-day figure.
- **2026-10-28.** 0.3.1: neutral figures in the tests and examples; contract form in three groups, session form shows its day, +N days and pause reasons; render check of the form and the chart.
- **2026-10-28.** 0.3.0: panel in the siblings' design language. Fixed hero and key-cap footer with the page scrolling between; Track is the live card, a compact cycle card (pace, this week, one money line), three recent sessions and an activity chart (week or 8 weeks); Month has the package, one chart by day or week with a legend, then the day list with accent day rows and its actions above it. KeyField keeps the caret in view; History scrolls the selected row into view. New fanned preview. Review fixes: paste read in chunks under the cap, half cents round up, live hours split at a terms change, resume checks overlaps, fractional VAT in reports, sessions listed on every day they have work on, DST day rows.
- **2026-10-28.** 0.2.1: helper arguments go as JSON on stdin; refusals and toasts carry no company names, tags or report file names.
- **2026-10-28.** 0.2.0: companies, contract periods from any date (prorated), billing cycles from any day, month page (every day and session, chart clicks), companies page, extra hours billed or waived per cycle, reports in MD/CSV/HTML, KeyField instead of Qt text controls, neutral default terms. Display name Freelance Worklog.
- **2026-10-27.** 0.1.0: timer, automatic pauses with a prompt on return, review with summary, add time, history, week and month figures, reports.
