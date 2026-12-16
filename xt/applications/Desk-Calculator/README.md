# Desk Calculator

A single-file scientific desktop calculator for checking a quote, working out angles and reviewing the arithmetic afterwards. Run it with Perl 5.20 or newer, its core modules and wxPerl. The program keeps memory and the last 100 calculations for the current session only.

```bat
perl desk-calculator.pl
```

Type an expression and press Enter, or use the keypad. The result field always holds the last successful calculation. **Copy result** puts that number on the clipboard. Double-click a history entry or select it and choose **Recall** to restore the expression and its angle unit. An earlier `Ans` is expanded to the value it had when the calculation was recorded.

## A practical test

1. Enter `125 * (1 + 8.25%)`. The result is **135.3125**. Choose **M+** to store it.
2. Enter `Ans * 4` to get **541.25**. Choose **Copy result** and paste it into a text editor.
3. Choose **Clear**, then **MR**, then type ` * 2` and press Enter. Expect **270.625**.
4. Calculate `sin(30)` in Degrees and `sin(pi/2)` in Radians. Expect **0.5** and **1**. Recall the earlier angle and check that Degrees is restored.
5. Enter `1/0`. The status bar explains the failure. The prior result, memory and history are preserved. Correct the input and calculate again.
6. Repeat with the EXE and the installed application, including a launch from a different folder. Resize the window, navigate the controls with Tab and confirm the history remains usable.

## Expression rules

- Use `*` for multiplication. Functions take parentheses. Numbers accept a decimal point and scientific notation, for example `2.5e-3`.
- `^` raises to a power, so `-2^2` gives **-4**. The postfix `%` divides the preceding value by 100.
- `log` uses base 10, `ln` uses base e. Supported functions also include `abs`, `sqrt`, `exp`, `sin`, `cos` and `tan`.
- `Ans` refers to the last successful result. **M+** and **M-** adjust memory by that result. **MC** resets memory. **MR** inserts the stored number.
- The parser accepts arithmetic only, with a 512-character limit. Results use floating-point arithmetic and show up to 14 significant digits.

## Automated checks

```bat
perl desk-calculator.pl --self-test
perl desk-calculator.pl --smoke-test
```

The first command exercises arithmetic, malformed input, memory and history without loading wxPerl. The second requires a working desktop. It opens the frame, calculates the hypotenuse of a 3–4–5 triangle, updates memory, recalls the expression and closes. Both commands signal failure with a nonzero exit code.

