# Duplicate code and combined maintenance

Install the application bundle, the shared Ruby analyzer bundle and the local Node CLI from the repository root.

```sh
bundle install
BUNDLE_GEMFILE=tools/cleanup/Gemfile bundle install
npm ci --prefix tools/deduplicate --ignore-scripts
npm audit --prefix tools/deduplicate
codex login status
```

Use Node 18 or newer with npm. Flay and Debride share a locked bundle independent of the Rails application. All commands use the same disposable PostgreSQL and test coverage setup as [cleanup](../cleanup/README.md). Review the Codex access requirements in that guide. Only use fix mode on trusted projects you are authorized to share with your Codex provider.

| Command | Report |
| --- | --- |
| `bin/deduplicate --scan` or `--fix` | `tmp/reports/duplicate_code.md` |
| `bin/maintain --scan` or `--fix` | `tmp/reports/maintenance.md` with unused code and duplicates |
| `bin/cleanup --scan` or `--fix` | `tmp/reports/unused_code.md` |

Use `--verify` on any command to run `bin/verify` independently. Scans run the full RSpec suite and generate local test and analysis artifacts. They do not request Codex review or edit application sources. Fix mode also skips Codex when there are no eligible candidates.

## Reading the report

Flay looks for structural similarities in Ruby and ERB at a mass threshold of 10. jscpd looks for matching blocks of at least four lines and 25 tokens in app, lib and spec, including JavaScript and CSS. RuboCop checks duplicate Ruby definitions and branches. These results can overlap. A match by itself does not prove that two features should share a rule.

Prism checks the source structure and exact method text against the fresh SimpleCov report. The runner limits automatic changes to clean, tracked files in eligible service, operation and library paths. Dynamic constructs, security-sensitive paths, inherited classes, comments within the method, uncovered executable body lines and ambiguous matches can disqualify a candidate. Tests, frontend code, controllers, models, migrations and public methods remain review-only.

For a plain class with identical private methods under different names, the runner can keep one implementation and alias the other names. For sibling service or operation classes with the same sole private helper, it can extract a private module into a new file under the same namespace and include it in the classes. This requires matching directory and class names such as `billing/invoice.rb` and `Billing::Invoice`. Existing and ignored destinations are protected. Review module names and ownership changes in the diff. The runner deliberately leaves near matches, nested module layouts and cases requiring a new domain design for manual review.

## Verification and recovery

Codex runs read-only and may select only proposed IDs. The Ruby runner constructs the source edits. In the combined command, cleanup plans first. Deduplication defers files already selected for cleanup. A single lock covers both stages. One full RSpec baseline serves both, and one final verification runs after a batch of edits.

If verification raises or exits unsuccessfully, the runner restores edited files and removes generated modules whose contents still match its output. It leaves intervening user edits in place and warns about them. A hard process kill or machine failure can interrupt restoration. Inspect `git status` and `git diff` before retrying. The commands do not stage, commit, push or deploy. Existing uncommitted work can affect the baseline or verification even when those files are ineligible for editing.
