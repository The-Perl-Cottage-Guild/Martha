# Hello Desktop

Compare working hours for up to four people, find the next common meeting time and copy an invitation. The tool works offline and stores nothing. Run with Perl and Wx.

    perl hello-desktop.pl

Use fixed offsets for the proposed date. If a region changes its clocks, adjust its offset manually. This sample treats 09:00–17:00 Monday through Friday as working hours. It searches a week forward in 15-minute steps.

## Acceptance

1. Enter 2026-12-17, 14:30 UTC, 30 minutes. Keep Houston at -06:00, New York at -05:00 and London at +00:00.
2. Press Ctrl+F. The time becomes 15:00 UTC. Check Houston 09:00, New York 10:00 and London 15:00.
3. Press Ctrl+I and paste the invitation into Field Notes. Verify all three local times.
4. Add Tokyo at +09:00. A search should explain there is no common slot. Clear the fourth name to omit it.
5. Try an invalid date. Copy must be disabled and no previous invitation should linger. Correct it and verify recovery.
6. Repeat on the packaged EXE and the installed copy. Check keyboard navigation at 125% scaling.

Run --self-test for date/offset assertions and --smoke-test for a short GUI check. Neither test writes to your clipboard.

