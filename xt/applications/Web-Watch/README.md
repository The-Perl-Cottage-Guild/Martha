# Web Watch

Monitor a single HTTPS endpoint using a worker thread and a responsive desktop UI.
The offline demo is selected initially. No network requests occur until you clear
that checkbox and choose Check now or Start monitoring. Use only addresses you
intend to contact. TLS certificates are verified; redirects are not followed.
It checks HEAD status and response time, not page content or full site health.

Run with wxPerl using `perl web-watch.pl`. Run `--self-test` for deterministic
worker and URL tests without Wx; `--smoke-test` opens the window and verifies
the first offline result. Actual HTTPS needs IO::Socket::SSL and Net::SSLeay.

## Acceptance

1. Check five times in offline mode. Observe OK, redirect, HTTP error, simulated
   connection error and OK. Summary should show 40% OK.
2. Select each row to inspect details. Export to a new TSV and verify five rows.
3. Start monitoring and stop it; verify no new checks arrive after the current one.
4. In a controlled network fixture, explicitly enable HTTPS and test a valid
   certificate and a rejected certificate. Never disable TLS verification.
5. Package, extract, and install on a clean Windows machine. Compare offline
   behavior and, where the test fixture permits, real HTTPS behavior.

