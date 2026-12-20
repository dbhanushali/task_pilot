---
name: rails-authorization
description: Implement access control and authorization policies with user and organization isolation.
---

# Rails Authorization

## Objective

Enforce correct access control.

## Discovery

- Inspect existing authorization patterns.
- Identify roles, ownership and scoping rules.
- Review affected queries.

## Implementation

- Authorize every protected action.
- Re-scope nested identifiers.
- Prevent cross-user and cross-organization access.
- Keep authorization server-side.

## Verification

- Test allowed and denied cases.
- Test wrong-role and cross-user scenarios.
- Review query scoping.
