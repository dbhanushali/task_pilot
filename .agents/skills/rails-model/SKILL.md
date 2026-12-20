---
name: rails-model
description: Implement Rails models, validations, associations, scopes and domain behaviour with database integrity and tests.
---

# Rails Model Development

## Objective

Implement model behaviour safely and testably.

## Discovery

- Inspect existing model conventions and associations.
- Review schema constraints and indexes.
- Identify affected business rules.

## Implementation

- Add validations and associations consistently.
- Use database constraints where appropriate.
- Keep business rules reusable.
- Avoid N+1 queries in model methods.

## Verification

- Run model and request specs.
- Check migration safety.
- Review authorization and data isolation.
