# Reviewing unused Ruby code

Use the project's Ruby, Bundler, PostgreSQL and browser dependencies. Install both bundles using the [repository instructions](../../README.md#unused-ruby-code). Use a local test role that can create disposable databases. The app's database safety checks and full coverage policy apply. Run one cleanup at a time, separately from other tests and editors that change the same sources.

| Command | Behavior |
| --- | --- |
| `bin/cleanup --scan` | Run Debride in Rails mode, RuboCop's unused assignment check, Rails unused routes and a fresh full RSpec coverage run. Write `tmp/reports/unused_code.md`. No Codex login or source edits. |
| `bin/cleanup --fix` | Run the same scan, request a read-only Codex review if eligible changes exist, apply selected deletions and run `bin/verify` when code changes. |
| `bin/cleanup --verify` | Run `bin/verify` independently and preserve the last scan report. CI includes an advisory check for the separate cleanup bundle. |

All modes use Rails test configuration. They can create and migrate the disposable test database and write ignored logs and coverage artifacts. Use the default `task_pilot_cleanup_test` or point `TEST_DATABASE_URL` at a dedicated empty test database ending in `_test`. A local `develop` or `origin/develop` ref is needed for coverage unless you supply `COVERAGE_BASE`. The repository's preflight mode permits an empty changed Ruby scope. Every changed app or lib Ruby file remains subject to full line and branch coverage.

## Review and safety

Use a current Codex CLI and check `codex login status` before requesting fixes. Review uses `codex exec --ignore-user-config --ephemeral --sandbox read-only` with the account default model. Set `CLEANUP_CODEX_MODEL` to select an available model. Only use this mode on code you can share with your Codex provider. Review may read repository files and consume account quota. The CLI returns candidate IDs through a JSON schema. The Ruby runner validates those IDs and performs the edits itself. Unknown IDs, duplicates and review failures stop the run.

Only clean tracked Ruby files in `app/services`, `app/operations` or `lib` with eligible paths are considered. Registration, identity and other security-related paths are excluded. The runner skips symlinks, hard links and files with common reflection patterns. It allows two kinds of deletion.

- A standalone, single-use local assignment of a simple literal inside a method when RuboCop marks the correction safe. The final expression is preserved.
- A single uncalled private instance method at the end of a class without an explicit superclass, immediately following a standalone private declaration. Its body must have measured but unexecuted code, a matching Debride finding and no other literal reference in the Git search.

Review the remaining findings manually. Indirect method calls, framework entry points and external API consumers can be invisible to static analysis. Rails reports routes with missing handlers. SimpleCov identifies unexecuted lines. Neither finding alone authorizes deletion. The runner never deletes whole files, migrations, tests, routes or dependencies.

Review `git diff` and the report after each run. If verification fails, the runner restores its own edits when the file still matches its output. It preserves intervening changes and warns about them. A hard kill can interrupt restoration. Inspect the working tree before retrying. Cleanup does not stage, commit, push or deploy.
