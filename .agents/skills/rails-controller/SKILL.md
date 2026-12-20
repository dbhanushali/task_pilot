---
name: rails-controller
description: Implement Rails controllers and request handling while keeping controllers thin and consistent with existing conventions.
---

# Rails Controller Development

## Objective

Handle requests without moving business logic into controllers.

## Discovery

- Inspect existing controllers and routes.
- Identify shared operations and error formats.
- Review authorization requirements.

## Implementation

- Keep controllers focused on parsing, authorization and rendering.
- Reuse domain operations.
- Use strong parameters.
- Return consistent error responses.

## Verification

- Run request specs.
- Check authentication and authorization boundaries.
- Run linting and security checks.
