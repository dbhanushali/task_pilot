# Local performance verification

Run `bin/autopilot` for one full verification and both maintenance scans. It reuses the fresh SimpleCov report. No application source is edited in this mode. Use `bin/autopilot --fix` only to opt into [Codex-reviewed edits](../deduplicate/README.md). Fix mode runs a baseline before editing and full verification even when no edits qualify. Failure after edits triggers the maintenance runner's restoration checks.

| Command | What runs |
| --- | --- |
| `bin/performance` | Local Chrome and API experiments |
| `bin/verify` | Existing CI, local performance and Git whitespace checks |
| `bin/autopilot` | Verification and both maintenance reports in one pass |
| `bin/ci` | Existing hosted verification, independent of the local performance tools |

## Prerequisites and isolation

Use the project Ruby and locked application bundle, PostgreSQL with database creation permission, Chrome or Chromium, curl, tar and unzip. Full CI also needs libvips, a compatible ChromeDriver and the coverage comparison branch. If Chrome discovery fails, set `CHROME_PATH` to the installed executable. Use an ordinary user with a working browser sandbox.

The installer targets macOS and Linux on ARM64 and x86-64. It checks pinned [Node](https://nodejs.org/dist/v24.24.0/SHASUMS256.txt), [k6](https://github.com/grafana/k6/releases/tag/v2.4.0) and [Toxiproxy](https://github.com/Shopify/toxiproxy/releases/tag/v2.13.0) downloads by SHA-256, caches them in `tmp/performance-bin`, and uses the local Node runtime for locked npm installs with lifecycle scripts disabled. The application bundle and system Node version remain unchanged. Run `npm audit --prefix tools/performance` when reviewing dependency updates. Update platform digests with each new binary release.

Use a disposable PostgreSQL instance. `TEST_DATABASE_URL` selects the test connection. The standalone performance command defaults to `task_pilot_performance_test`. Autopilot defaults to `task_pilot_cleanup_test`. The performance runner creates a separate random database, migrates it, inserts a synthetic policy publication and starts Rails on a loopback port. The worker enables CSRF protection and in-memory throttling, requires test mail, and verifies one pending user. It stops the server and proxy and drops only its own temporary database on normal completion or handled failure. A hard kill can interrupt cleanup. No real inbox or remote load target is required.

## Interpreting results

[profile.json](profile.json) contains initial regression budgets. Review them against repeated measurements on your hardware. These checks exercise Rails in test mode. They cannot measure a physical device, production caching, carrier radio behavior or production capacity.

- Lighthouse audits `/register` with mobile simulation. Minimum scores are 70 for performance and 90 for accessibility. The report includes largest contentful paint, layout shift and zero-score audit IDs.
- Playwright opens a fresh 360 × 740 touch context in Chrome. DevTools applies 6× CPU slowdown, 150 ms latency, 800 kbit/s download and 300 kbit/s upload. The browser checks horizontal overflow and submits the real signup form with synthetic details. Reaching the check-email heading must take under 20 seconds with no uncaught page errors.
- k6 runs against Rails directly and through Toxiproxy with the same network settings. Two virtual users share 20 iterations on the verification instructions endpoint. Each profile also checks three policy endpoints once. All requests must return nonempty JSON objects or arrays with status 200 within two seconds. Redirects are disabled. The slow profile must demonstrate at least 100 ms latency. The reported p95 covers the complete profile, including the policy probes.
- Add versioned, read-only JSON paths under `paths` for one probe per profile. Use `repeatPath` for a repeatable GET, and `iterations` for 2–100 samples. Keep requests within application rate limits. URLs, credentials, query strings and traversal are rejected. Endpoints requiring authentication, write requests or other response shapes need their own synthetic scenario.

Read `tmp/reports/performance/mobile.json`, `direct.json` and `slow.json` together with the command exit status. A failing run may leave partial results or earlier files. A missing tool, failed check or exceeded budget returns a nonzero exit status. Lighthouse scores fluctuate. Investigate regressions before changing thresholds.
