# Task Pilot

A personal productivity and task management application built with Ruby on Rails.

## Table of Contents

- [Overview](#overview)
- [Business Objectives](#business-objectives)
- [Project Status](#project-status)
- [Core Features](#core-features)
- [Technology Stack](#technology-stack)
- [Prerequisites](#prerequisites)
- [Quick Start](#quick-start)
- [Configuration](#configuration)
- [Database](#database)
- [Architecture](#architecture)
- [Application Modules](#application-modules)
- [Development Principles](#development-principles)
- [Testing](#testing)
- [Security](#security)
- [Code Quality](#code-quality)
- [AI-Assisted Development](#ai-assisted-development)
- [Git Workflow](#git-workflow)
- [Development Commands](#development-commands)
- [Documentation](#documentation)
- [Definition of Done](#definition-of-done)
- [Deployment](#deployment)
- [License](#license)

## Overview

Task Pilot helps individuals organize personal and professional responsibilities through areas, projects, tasks, priorities, recurring activities, and progress tracking.

The application is designed as a Rails modular monolith with a responsive Rails-rendered interface. React.js remains a future frontend direction.

## Business Objectives

- Centralize personal and professional responsibilities.
- Organize tasks under meaningful areas and projects.
- Prioritize tasks according to importance and urgency.
- Reduce manual planning and repetitive work.
- Improve productivity and accountability.
- Support data-driven decision-making.
- Provide a responsive experience across devices.

## Project Status

Under active development. Features are delivered incrementally through independently defined modules and features.

The active module is M001 – User Authentication and Authorization. See [current development state](docs/project/CURRENT_STATE.md).

## Core Features

Planned and in-progress application capabilities include:

- User authentication and authorization
- User profile management
- Area management
- Project management
- Task management
- Task prioritization
- Recurring tasks
- Inbox and quick task creation
- Notes and attachments
- Reminders and notifications
- Calendar integration
- Productivity dashboard
- Reports and analytics
- Templates
- User preferences

Refer to the [feature registry](docs/features/FEATURE_REGISTRY.md) and [module registry](docs/modules/MODULE_REGISTRY.md) for implementation status.

## Technology Stack

| Component | Technology |
|---|---|
| Language | Ruby |
| Framework | Ruby on Rails |
| Database | PostgreSQL |
| Architecture | Modular monolith |
| Frontend | Rails-rendered responsive UI (ERB, Turbo, Stimulus) |
| Testing | RSpec |
| Version Control | Git |
| Repository Hosting | Bitbucket, with a GitHub Actions mirror |

Use the repository as the authoritative source for versions.

| Dependency | Source |
|---|---|
| Ruby | `.ruby-version` |
| Rails | `Gemfile.lock` |
| Ruby dependencies | `Gemfile` and `Gemfile.lock` |
| Database configuration | `config/database.yml` |

See [technology stack](docs/project/TECH_STACK.md) for the complete baseline.

## Prerequisites

Install the following software:

- Git
- Compatible Ruby version (see `.ruby-version`)
- Bundler
- PostgreSQL
- Additional services required by the application, including libvips for image processing

Verify the development environment.

```bash
ruby --version
bundle --version
psql --version
git --version
```

## Quick Start

Clone the repository.

```bash
git clone <repository-url>
cd task_pilot
```

Install dependencies.

```bash
bundle install
```

Prepare the database and start the development server.

```bash
bin/setup
```

Or prepare the database without starting the server.

```bash
bin/setup --skip-server
```

Start the development server separately when needed.

```bash
bin/dev
```

Open the application.

```text
http://localhost:3000
```

## Configuration

Application configuration is managed through Rails configuration files, credentials, and environment variables.

Use `.env.example` as a reference when the project provides it.

### Configuration Rules

- Never commit confidential credentials.
- Never commit production environment variables.
- Never commit Rails master keys.
- Keep environment-specific configuration separate.
- Use placeholders in configuration examples.

## Database

The application uses PostgreSQL.

### Prepare Database

```bash
bin/rails db:prepare
```

### Run Migrations

```bash
bin/rails db:migrate
```

### Check Migration Status

```bash
bin/rails db:migrate:status
```

### Open Database Console

```bash
bin/rails dbconsole
```

### Open Rails Console

```bash
bin/rails console
```

### Database Standards

- Maintain referential integrity.
- Use appropriate database constraints.
- Create indexes based on query requirements.
- Avoid unsafe production migrations.
- Prevent N+1 queries.
- Consider transaction and concurrency requirements.

See [database design](docs/database/DATABASE_DESIGN.md) and [migration rules](docs/database/MIGRATION_RULES.md).

## Architecture

Task Pilot follows a modular monolith architecture.

The application prioritizes Rails conventions, maintainability, clear responsibilities, and incremental development.

### Architecture Guidelines

- Maintain clear module boundaries.
- Keep business rules in appropriate domain objects.
- Keep controllers focused on request handling.
- Reuse existing application components.
- Introduce abstractions when justified.
- Support future API and mobile clients.
- Avoid unnecessary architectural complexity.

See [architecture overview](docs/architecture/ARCHITECTURE.md), [design patterns](docs/architecture/DESIGN_PATTERNS.md), and [module boundaries](docs/architecture/MODULE_BOUNDARIES.md).

### Directory Structure

| Directory | Responsibility |
|---|---|
| `app/models` | Domain models and persistence |
| `app/controllers` | Request handling |
| `app/views` | User interface templates |
| `app/helpers` | Presentation helpers |
| `app/jobs` | Background processing |
| `app/mailers` | Email delivery |
| `app/javascript` | JavaScript functionality |
| `config` | Application configuration |
| `db` | Migrations and schema |
| `lib` | Supporting libraries |
| `spec` | RSpec automated tests |
| `docs` | Project documentation |
| `.agents/skills` | AI development workflows |

## Application Modules

Modules are identified using a unique module ID. Features are identified using a module ID and feature ID.

### Naming Convention

| Type | Example |
|---|---|
| Module | M001 |
| Feature | M001-F001 |
| Feature Name | User Registration |

See the [module registry](docs/modules/MODULE_REGISTRY.md) for the complete list.

## Development Principles

All development must follow these principles.

- Rails conventions
- Convention over configuration
- Modular monolith architecture
- Single responsibility
- SOLID principles
- DRY
- KISS
- YAGNI
- Test-driven development
- Security by design
- Performance by design
- Database integrity
- Responsive design
- Accessibility
- Incremental feature delivery
- Maintainability
- Observability
- Backward compatibility where required

See [development principles](docs/standards/DEVELOPMENT_PRINCIPLES.md) and [coding standards](docs/standards/CODING_STANDARDS.md).

## Testing

Automated tests are required for application behavior.

### Testing Requirements

- Write regression tests for bug fixes.
- Cover successful and unsuccessful scenarios.
- Verify authentication and authorization.
- Test relevant edge cases.
- Verify business rules.
- Maintain independent and repeatable tests.

### Run RSpec

```bash
bundle exec rspec
```

### Run Specific Tests

```bash
bundle exec rspec spec/models
bundle exec rspec spec/requests
```

### Run Rails Tests

For applications using Rails' built-in test framework:

```bash
bin/rails test
```

See [testing strategy](docs/testing/TESTING_STRATEGY.md) and [testing checklist](docs/testing/TESTING_CHECKLIST.md).

## Security

Security is a mandatory development requirement.

### Security Standards

- Authentication and authorization
- Input validation
- Strong parameters
- SQL injection prevention
- Cross-site scripting prevention
- Cross-site request forgery protection
- Secure session management
- Secure password handling
- Secret management
- Access control
- Sensitive data protection
- Dependency vulnerability management
- Secure file handling
- Security event logging

Security-sensitive changes require additional review.

See [security requirements](docs/security/SECURITY.md), [secure development rules](docs/security/SECURE_DEVELOPMENT_RULES.md), and [security checklist](docs/security/SECURITY_CHECKLIST.md).

## Code Quality

Run the applicable checks before submitting changes.

### Coding Standards

```bash
bundle exec rubocop
```

### Security Analysis

```bash
bundle exec brakeman
```

### Dependency Security

```bash
bundle exec bundle-audit check --update
```

### Continuous Integration

```bash
bin/ci
```

Full local verification is also available.

```bash
bin/verify
```

The repository's CI configuration defines the required automated quality checks. See [quality checks](docs/development/QUALITY_CHECKS.md).

## AI-Assisted Development

This project supports AI-assisted software development.

AI coding agents must follow the instructions defined in [AGENTS.md](AGENTS.md).

### AI Development Requirements

- Inspect existing implementations before making changes.
- Read only relevant project documentation.
- Follow established application conventions.
- Reuse existing components.
- Write appropriate automated tests.
- Avoid unrelated modifications.
- Preserve existing user changes.
- Verify generated code.
- Review security and performance implications.
- Report checks that could not be completed.

### AI Configuration

| Location | Purpose |
|---|---|
| `AGENTS.md` | Project-wide AI instructions |
| `.agents/skills/` | Specialized development workflows |
| `docs/` | Technical and business documentation |
| `config/ci.rb` | Automated verification |

## Git Workflow

Development follows a structured branching strategy.

| Branch | Purpose |
|---|---|
| `production` | Production-ready code |
| `develop` | Integrated development |
| `feature/*` | Feature development |
| `bugfix/*` | Bug fixes |
| `release/*` | Release preparation |
| `hotfix/*` | Urgent production fixes |
| `chore/*` | Maintenance tasks |

### Branch Naming

```text
feature/M001-F001-user-registration
bugfix/M001-registration-validation
chore/update-development-tools
```

### Commit Examples

```text
feat(auth): implement user registration
fix(auth): prevent duplicate registrations
test(auth): add registration request specs
docs(auth): document registration requirements
refactor(auth): simplify registration workflow
```

See [Git workflow](docs/development/GIT_WORKFLOW.md).

## Development Commands

| Command | Purpose |
|---|---|
| `bundle install` | Install dependencies |
| `bin/rails server` | Start Rails server |
| `bin/rails console` | Open Rails console |
| `bin/rails routes` | Display application routes |
| `bin/rails db:prepare` | Prepare database |
| `bin/rails db:migrate` | Run migrations |
| `bin/rails db:migrate:status` | Check migration status |
| `bin/rails dbconsole` | Open database console |
| `bin/rails zeitwerk:check` | Check autoloading |
| `bundle exec rspec` | Run RSpec tests |
| `bundle exec rubocop` | Check coding standards |
| `bundle exec brakeman` | Run security analysis |
| `bundle exec bundle-audit check --update` | Audit dependencies |
| `bin/ci` | Run configured CI checks |
| `bin/verify` | Run local verification |

Commands requiring optional tools are available after those tools have been configured.

## Documentation

Project documentation is maintained in the `docs` directory.

| Document | Location |
|---|---|
| Documentation Index | `docs/project/README.md` |
| Project Overview | `docs/project/PROJECT_OVERVIEW.md` |
| Architecture | `docs/architecture/ARCHITECTURE.md` |
| Development Principles | `docs/standards/DEVELOPMENT_PRINCIPLES.md` |
| Coding Standards | `docs/standards/CODING_STANDARDS.md` |
| Application Modules | `docs/modules/` |
| Database Standards | `docs/database/` |
| Testing Strategy | `docs/testing/TESTING_STRATEGY.md` |
| Security Requirements | `docs/security/SECURITY.md` |
| Performance Guidelines | `docs/standards/PERFORMANCE.md` |
| API Documentation | `docs/api/` |
| Git Workflow | `docs/development/GIT_WORKFLOW.md` |
| AI Development | `AGENTS.md` |
| Definition of Done | `docs/development/DEFINITION_OF_DONE.md` |
| Deployment | `docs/deployment/DEPLOYMENT.md` |
| Troubleshooting | `docs/development/QUALITY_CHECKS.md` |

## Definition of Done

A feature is considered complete when:

- Acceptance criteria are satisfied.
- Business requirements are implemented.
- Applicable automated tests pass.
- Coding standards are satisfied.
- Security requirements are satisfied.
- Database changes are reviewed.
- Performance implications are evaluated.
- Relevant edge cases are handled.
- Applicable responsive UI requirements are satisfied.
- Documentation is updated.
- Required CI checks pass.
- Code review is completed.

See [Definition of Done](docs/development/DEFINITION_OF_DONE.md).

## Deployment

Deployment procedures are maintained in the operations documentation.

Production releases must follow the approved deployment, migration, verification, and recovery procedures.

See [deployment runbook](docs/deployment/DEPLOYMENT.md) and [release checklist](docs/deployment/RELEASE_CHECKLIST.md).

## Contributing

Contributors must follow the project's development principles, testing strategy, and Git workflow. Review the relevant contribution guidelines before submitting changes.

## Maintainer

Dipen Bhanushali

## License

Refer to the repository's license terms. Do not assume permission to use or distribute the source code without an applicable license.