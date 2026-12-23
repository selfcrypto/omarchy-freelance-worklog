# Hours Worked

Omarchy bar plugin for billable hours: one client or several, packages or hourly.

It was called Freelance Worklog up to 0.3.14. The plugin id, the `worklog` commands and the data folder are the same.

- Start, pause and resume from the pill or the panel; the session pauses itself on lock, idle and suspend and asks what to do when you are back.
- Ending a session opens a review: what you did, tags, the company, the times (editable), confirm.
- Reopen the session that ended last and keep working on it: the panel asks whether the time since it ended counts as work or stays out, and the new time is added to it at confirm.
- Add time you did not track, including a session that is still running ("11:00-16:00, 17:00-now").
- Companies with contract terms that change from any date: a monthly package (hours, fee, VAT, standard rate, extra hour rate) or hourly billing. A change in the middle of a cycle is prorated by days.
- Billing cycles per company: the calendar month, or a month from any day (the 15th to the 14th).
- The cycle against its terms with its pace and this week's hours, the price against the standard rate, extra hours billed, billed at a rate of that cycle alone, or waived; an activity chart of this week by day or the last 8 weeks.
- A session billed in the cycle you pick (the one before, its own or the next): its hours count in that cycle's package or extra hours, and every view and report keeps the day it was worked.
- A month page with the package, one chart by day or by week, and every day with its sessions (hover for details, click to edit, + to add time on a day); history by week.
- Reports for the client, weekly or monthly, in English or Spanish: Markdown, CSV and an HTML page that prints to PDF.

## Requirements

Omarchy 4.0.5 or later (Quickshell 0.3, Qt 6.12), `python3` (standard library only), `wl-paste` and `wl-copy` (wl-clipboard, for paste and copy in the text fields). All ship with Omarchy.

## Install

```bash
omarchy plugin add https://github.com/selfcrypto/omarchy-freelance-worklog
omarchy restart shell
```

Run in a terminal, `plugin add` asks whether to enable it and in which bar section (left, center or right; right is preselected). `--yes` skips both questions and places it on the right. To move it later: `omarchy bar move io.github.selfcrypto.worklog --section left|center|right`.

## Use

| Where | What |
|---|---|
| Pill, left click | Panel |
| Pill, right click | Start, pause, resume |
| Pill, middle click | End the session |
| Panel | `space` start/pause, `enter` edit the session (running or paused), `e` end, `d` discard, `r` reopen the last session, `n` add time, `m` month, `h` history, `a` activity week or 8 weeks, `c` next company, `C` (or the gear) companies and terms, `esc` close |
| Text fields | Drag, Shift+arrows or a double click select; Ctrl+C, Ctrl+X, Ctrl+V (and Omarchy's Super+C/X/V) copy, cut and paste; Ctrl+arrows move by word |

Hyprland keys, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + W", "Hours Worked start/pause", "omarchy-shell worklog toggle")
o.bind("SUPER + ALT + SHIFT + W", "Hours Worked end session", "omarchy-shell worklog stop")
```

`omarchy-shell worklog reopen` continues the session that ended last and counts the time since it ended as work. A session that ended more than 3 hours ago is reopened from the panel, which asks first.

Companies and their terms: the companies page (the gear, or `C`). The first run creates one company, "Company" (40 h a month for 2.000 + VAT 21 %, 50 an hour); rename it and set its billing cycle and terms there. Terms start on a date, so past months keep the terms they had.

Settings (UI and reports only): `omarchy bar set io.github.selfcrypto.worklog <key> <value>`. Keys and defaults are in `manifest.json`.

PDF: open the HTML report in a browser and print, or `chromium --headless --print-to-pdf=report.pdf report.html`.

Data: `~/.local/share/omarchy-worklog/` (a copy of `worklog.json` is kept in `backups/` before the first change of each day). Reports: `~/Documents/Worklog/`.

Ledger size: the helper reads and writes at most 64 MB of `worklog.json` (decades of sessions). A save that would pass it is refused and nothing changes, so the ledger always stays readable. To raise the bound, set `WORKLOG_MAX_LEDGER_MB` for the shell (for example `export WORKLOG_MAX_LEDGER_MB=128` in `~/.config/uwsm/env`, then log out and in), or for one export by hand:

```bash
cd ~/.config/omarchy/plugins/io.github.selfcrypto.worklog
echo '["export", "--month", "this", "--company", "all"]' | WORKLOG_MAX_LEDGER_MB=128 python3 -I worklog.py --stdin
```

## Update

```bash
omarchy plugin update io.github.selfcrypto.worklog
omarchy restart shell
```

## Remove

```bash
omarchy plugin remove io.github.selfcrypto.worklog
omarchy restart shell
```

Removing the plugin keeps your data and reports. Delete `~/.local/share/omarchy-worklog/` and `~/Documents/Worklog/` by hand if you want them gone.

## What it runs

`python3 -I worklog.py --stdin` (the data helper, under `timeout`; its arguments go as JSON on stdin, so summaries, tags and terms never show in the process list), `omarchy-hyprland-session-locked` (lock detection), `omarchy-notification-send` (toasts, under `timeout`), `omarchy-shell shell summon` (opens its own panel), `wl-paste` only on paste and `wl-copy` only on copy or cut (the text goes on its stdin). No network access, no sudo, no other files written than the data folder and the reports.

## License

MIT, see `LICENSE`.
