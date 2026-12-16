# Ledger Book

A single hand-written wxPerl application for a small workshop's cash ledger. The Perl script contains the entire interface, sample records, validation, storage and tests. It needs Perl with its core modules and a working Wx installation for graphical runs. It uses no XRC, external artwork, network or database.

## Run

From this directory, run any of the following commands.

```text
perl ledger-book.pl
perl ledger-book.pl --self-test
perl ledger-book.pl --smoke-test
```

The self-test runs without Wx, uses a private temporary directory and exits nonzero on failure. The smoke test needs an interactive desktop. It opens the real window, filters the example ledger to Materials, checks two rows and a net of -184.75 USD, then closes automatically. The same arguments work with the packaged executable. Check its exit status if the build hides the console.

## Try it

1. Open the example. The seven transactions total 1085.00 USD in income, 305.95 in expenses and 779.05 net.
2. Filter by `materials`. Edit the hinges expense from 16.40 to 16.41. The displayed net becomes -184.76. Double-clicking a row also opens the editor.
3. Export the two visible rows to CSV. Choose **Save As** to save all seven entries to a separate JSON file. Clear the filter and verify the full net of 779.04.
4. Choose **New**, then **Open** the saved file. Add an income entry for 0.01 and confirm a net of 779.05. Try an invalid date such as 2025-02-29 and correct it in the same dialog.
5. Remove a row, cancel closing the window and check the unsaved changes remain. Try saving under an existing filename and confirm that the original file remains intact.

## Data and packaging

- Choose **New** for an empty ledger. Amounts use a decimal point and up to two decimal places. Choose Income or Expense to set the sign. Values are stored as integer cents in USD. The limits are 9,999,999.99 per transaction and 10,000 rows.
- Save As and CSV export create new files, suggesting a numbered name when needed. Existing files are never replaced. Ledger JSON contains the full records in plain text. Keep it in a private writable folder. No files are written beside the executable unless you choose that location.
- CSV is a filtered UTF-8 export for spreadsheets. Fields are quoted and formula-like text gets a leading apostrophe. Use JSON for reopening the ledger.
- In Martha select `ledger-book.pl` as the entry point. Run the source, build the EXE and repeat the smoke test against the EXE. Open the same JSON from the installed application to verify read/write behavior outside the source tree.

