# Testing

## Unit tests

```bash
cd ~/Work/omarchy-freelance-worklog
python3 -m unittest discover -s tests      # helper, 168 tests, ~90 s
node --test tests/                         # Model.js, 48 tests (sets TZ=Europe/Madrid itself)
QT_QPA_PLATFORM=offscreen /usr/lib/qt6/bin/qmltestrunner -input tests/qml   # KeyField, TimeField: 33 tests
bash tests/paste/run.sh                    # KeyField clipboard: UTF-8 text type, paste stopped early, 4096 bytes kept, copy on stdin, failed cut keeps the text, a late paste dropped after a form reload, an edit or a closed form, paste and copy settled when they cannot start (fakes in bin/, runs qs)
bash tests/helper/run.sh                   # HelperRunner: failed start, deadline and drain, bounded queue, merged calls, drafts of another session or base kept apart, output cap (runs qs)
python3 tests/panel/run.py                # Panel forms across a close: kept as typed, focus back, a moved-on review reloaded, saves carry their base, a discard carries its session id, a replaced review leaves and discards only its own session, deletes carry the row's base, the review's autosave and Back carry its session id, text typed before Esc is sent and shown again, a kept review takes a newer draft, away answers carry their session and pause (real Service.qml, helper calls intercepted), a failed away answer keeps its prompt and announces nothing, a panel whose queued draft merged with the other panel's takes the newer text on reopen (real Panel.qml on the real Service.qml), the reopen page's answers send the record it showed with their gap and the confirmation, Esc sends nothing, a session ended under a minute ago reopens without the page, Recent leaves out a continued record, a review whose record was edited since is refused (confirm and autosave) and shows the edit when opened again, the pill shows a continuation with its record's time and start, the review of a reopened session keeps a segment under a minute that joins its record and names the ones left out, and the real helper stores the same from its rows as from the whole session (runs qs offscreen)
bash tests/render/run.sh [png dir]         # session form (confirmed and running session) and chart at 280/400 px, dark and light: nothing spills, a bar has one tone, the live form keeps its running row (runs qs, magick)
```

## Static

```bash
/usr/lib/qt6/bin/qmllint -I ~/.local/share/qml-imports -I /usr/lib/qt6/qml *.qml
omarchy plugin validate ~/Work/omarchy-freelance-worklog
```

`unqualified` and `missing-property` on `QObject` (Style.font) are the baseline the other plugins have.

## Install and live check

```bash
git commit -am "…"
git -C ~/.config/omarchy/plugins/io.github.selfcrypto.worklog pull --ff-only
omarchy restart shell
journalctl --user --since -20s | grep -iE 'worklog.*(Error|TypeError)'   # nothing
omarchy-shell worklog status
```

Never test against the real data with confirm: use `discard`, or set `WORKLOG_DATA_DIR` for helper runs.

Cycle: `omarchy-shell worklog start`, `pause`, `resume`, `stop` (review page opens), `discard`; `status` after each.

Ask the user before these, they take the screen or keyboard:

1. Lock (`omarchy-shell lock lock`) while running: paused with `lock`, pill pulses; unlock: away page opens.
2. Idle: `omarchy bar set io.github.selfcrypto.worklog idlePauseMinutes 1`, hands off 70 s: paused back-dated; touch the mouse: away page. Set it back to 15.
3. Suspend and wake: paused at the last tick, away page after unlock.
4. Forms: Tab walks the fields, Ctrl+Enter submits, Esc leaves a field then the page. Live session: Enter on the track page opens the form, Save returns to track, the clock moves with the start; pause from the pill while the form is open and the panel returns to track.
5. Theme switch and the second monitor (`grim -o DP-2`).

Screenshot of the panel: `grim -o "$(hyprctl -j monitors | jq -r '.[]|select(.focused).name')" shot.png`.

## Test shell on scratch data

Runs the whole plugin on a scratch data folder; the real data is never opened.

1. Write `launch.sh`: `export WORKLOG_DATA_DIR=<scratch>/data`, `export PATH=<scratch>/bin:$PATH`, `exec omarchy-launch-shell`. A fake `<scratch>/bin/omarchy-hyprland-session-locked` that exits 0 while `<scratch>/locked` exists (else execs the real one) tests the lock pause without locking.
2. `while timeout 30 quickshell kill -p /usr/share/omarchy/shell/ --any-display; do :; done`, then `hyprctl dispatch 'hl.dsp.exec_cmd("<scratch>/launch.sh")'`.
3. Idle: `omarchy bar set io.github.selfcrypto.worklog idlePauseMinutes 1`, no input for 70 s; restore 15. Suspend: `kill -STOP` the shell for 95 s, then `kill -CONT`.
4. `omarchy restart shell` brings back the normal shell.
