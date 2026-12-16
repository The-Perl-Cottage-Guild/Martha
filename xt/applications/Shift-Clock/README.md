# Shift Clock

Track work and breaks against named tasks. The clock measures elapsed intervals independently of the quarter-second display refresh. The goal is a reminder based on work time only. Reaching it does not stop the clock or add time to the log.

## Use

Run `perl shift-clock.pl` with wxPerl. Enter a task, choose a goal in minutes and press **Start**. Zero turns the reminder off. Press **Pause** to count a break, **Resume** to continue work and **Finish** to add the session to the log. Select any completed session to see totals for that task. The main total also includes the active session.

Choose **Save log as** to keep a UTF-8 JSON log. **Open log** restores completed sessions and reusable task names. **Export CSV** produces a separate spreadsheet copy with local date stamps and numeric durations in seconds. Task names beginning with a formula character receive a protective apostrophe in CSV only. Save a JSON log to retain the original names.

The application writes only when you save or export. An active session lives in memory. Finish and save before signing out or suspending the computer. How long a suspended computer counts toward elapsed time depends on its clock. Logs use local times and have no time-zone conversion.

## Checks

- `perl shift-clock.pl --self-test` runs 17 checks using core Perl without opening any windows.
- `perl shift-clock.pl --smoke-test` opens a real window, uses timer events to start, pause, resume and finish a session, checks the resulting history entry and exits. It writes no log.
- For a manual pass, start a one-minute goal, pause for ten seconds, then resume. The break should increase while work and the countdown stay fixed. After sixty seconds of work the reminder should appear and the clock should continue. Finish and add another session for the same task.
- Save the log to a folder containing spaces, export CSV and reopen the JSON. Select either session to confirm both contribute to its task total. Delete one session, close the window and cancel the save decision. The window should remain open with the edited log.
- Repeat with the packaged executable, the extracted ZIP and the installed application. Open the same JSON log after upgrading to verify the log survives independently of the program.

