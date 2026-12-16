# Storm Track

Replay 18 fictional six-hour observations of Cedar, from 06 Sep 00Z to 10 Sep 06Z. The chart shows a fixed historical sequence for packaging tests. It provides no weather forecasts. The script contains the observations, drawing code, widgets and event handlers. It uses only Perl and Wx, with no network access, designer output, XRC, data files or local modules.

## Run

Use a Perl environment with wxPerl installed to open the desktop application.

```sh
perl storm-track.pl
```

Select an advisory in the table or click a plotted point. The white ring and summary identify the current observation. The bright line shows the path up to that time. The dim line shows the rest of the recorded path. **Previous** and **Next** step through the data. **Play** replays from the selection, pauses on request and stops at the last row. Press **Play** there to restart. Zoom follows the selected point. **Fit track** brings the entire path back into view.

## Verify

```sh
perl storm-track.pl --self-test
perl storm-track.pl --smoke-test
```

The first command runs ten TAP checks of the model, timestamps, selection and geometry without loading Wx. The second needs Wx and a graphical desktop. It opens the application, waits for paint, dispatches a **Next** button event, verifies the new selection, summary and repaint, then closes. Expect exit status zero. In a GUI-only Windows build, use the process exit status even if text output is hidden.

## Martha acceptance

1. Package `storm-track.pl` using the default settings. Repeat with the directory as input. Open the resulting project in the GUI and verify the same entry point.
2. Compare the Perl application, standalone EXE and installed application. Run the packaged copies from an unrelated working directory on a Windows machine without Strawberry Perl. Confirm the grid, coloured key, track and all 18 advisories are visible.
3. Choose row 12. Verify 08 Sep 18Z, 26.9 N, 66.8 W, Hurricane, 95 kt and 960 hPa. Switch to 250%, resize, then select another visible marker. Check the table follows and the marker recentres.
4. Return to **Fit track**. Play to the end, restart, pause, and close during playback. Check for a clean exit with no surviving process.

