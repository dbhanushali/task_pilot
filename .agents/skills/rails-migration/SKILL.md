---
name: rails-migration
description: Create safe database migrations for PostgreSQL with constraints, indexes, compatibility and rollback considerations.
---

# Rails Migration Development

## Objective

Change the database schema safely.

## Discovery

- Inspect current schema and affected tables.
- Review migration history and deployment constraints.
- Identify data backfill or compatibility needs.

## Implementation

- Prefer additive, reversible changes.
- Add constraints and indexes appropriately.
- Avoid unsafe production operations.
- Coordinate application and database changes.

## Verification

- Run migrations on a disposable database.
- Verify schema consistency.
- Run affected tests.
