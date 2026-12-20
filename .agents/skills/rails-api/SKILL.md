---
name: rails-api
description: Design and implement versioned Rails JSON APIs with explicit public fields, error formats and OpenAPI documentation.
---

# Rails API Development

## Objective

Implement versioned API behaviour consistently.

## Discovery

- Inspect existing API controllers and operations.
- Identify request and response contracts.
- Review OpenAPI and rswag conventions.

## Implementation

- Keep HTTP concerns in controllers.
- Share business operations with HTML flows.
- Render explicit public fields.
- Use the shared error format.

## Verification

- Run request and contract specs.
- Regenerate OpenAPI when contracts change.
- Check authentication and authorization.
