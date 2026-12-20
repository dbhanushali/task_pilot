---
name: rails-architecture
description: Make architecture and dependency decisions for a Rails modular monolith while preserving boundaries and avoiding unnecessary abstractions.
---

# Rails Architecture

## Objective

Make the smallest architecture decision that supports the requested feature.

## Discovery

- Inspect existing module boundaries and dependencies.
- Identify affected domains and shared operations.
- Review relevant architecture decision records.

## Implementation

- Prefer Rails-native functionality.
- Keep domain logic independent of presentation.
- Reuse business operations across HTML, API and jobs.
- Introduce abstractions only when justified.
- Avoid microservices unless a clear need exists.

## Verification

- Run focused tests.
- Run architecture and dependency checks.
- Review the final diff for unrelated changes.
