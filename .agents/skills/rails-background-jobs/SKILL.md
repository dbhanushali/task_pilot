---
name: rails-background-jobs
description: Implement background jobs with Rails conventions, idempotency, retries and operational safety.
---

# Rails Background Jobs

## Objective

Move suitable work out of the request cycle.

## Discovery

- Inspect existing job patterns.
- Identify retry and idempotency requirements.
- Review queue configuration.

## Implementation

- Keep jobs focused and idempotent.
- Handle failures explicitly.
- Avoid unsafe side effects.
- Preserve user data isolation.

## Verification

- Run job specs.
- Test retry and failure behaviour.
- Review queue and scheduling configuration.
