# Task Pilot Claude Project Memory

Follow `AGENTS.md` for all project rules. Key persistent requirements:

- Use installed skills from `.agents/skills/` whenever relevant. Load them before coding.
- Build order: JSON API first, domain functionality second, frontend last.
- Preserve tests, authorization, user isolation, and `bin/verify`.
- Use RSpec, maintain 100% changed Ruby line/branch coverage.
- Never disable security protections or weaken tests.

Claude skills are available at `.claude/skills` (symlink to `.agents/skills`).
