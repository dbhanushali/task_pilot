# Changelog

## Unreleased

### Added

- OpenAPI 3.0.3 documentation for the seven v1 registration operations, generated from rswag request specs. Swagger UI at `/api-docs` and JSON at `/api-docs/v1/openapi.json` are available in development and test.
- Added registration api with Devise gem with v1 apis with features User registration, Email uniqueness validation, Email format validation, Password Strength Validation, Password Confirmation, Accept Terms and Conditions, Privacy Policy Acknowledgement, Email verification, Resend verification Email, Verification link expiration, welcome email with Release v1.0.0 - 2026-12-19.


### Changed

- Registration HTTP handling now lives in `app/controllers/api/v1`. HTML and JSON controllers share registration operations.
- Generated Swagger files are ignored by Git. Follow the [generation instructions](README.md#json-api-and-swagger) after checkout and whenever the API contract changes.
