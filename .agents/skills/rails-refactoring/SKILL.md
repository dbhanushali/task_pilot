---
name: rails-refactoring
description: Refactor Rails code safely while preserving behaviour and improving maintainability.
---

# Rails Refactoring

## Objective

Improve code structure without changing behaviour.

## Discovery

- Identify the code smell or maintenance issue.
- Inspect tests and callers.
- Define behaviour to preserve.

## Implementation

- Make small, reversible changes.
- Avoid unrelated modifications.
- Preserve public contracts.
- Keep tests passing throughout.

## Verification

- Run affected tests.
- Review the final diff.
- Confirm no behaviour changes.
