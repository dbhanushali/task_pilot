---
name: rails-performance
description: Optimize Rails database queries and application performance based on measurements rather than assumptions.
---

# Rails Performance

## Objective

Improve performance without unnecessary complexity.

## Discovery

- Identify slow queries or endpoints.
- Inspect indexes and query patterns.
- Measure before changing code.

## Implementation

- Avoid N+1 queries.
- Use pagination for large collections.
- Avoid loading excessive records.
- Use background processing where appropriate.

## Verification

- Run relevant tests.
- Measure the affected path.
- Report actual results, not assumptions.
