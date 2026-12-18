# Changelog

## Unreleased

### Added

- OpenAPI 3.0.3 documentation for the seven v1 registration operations, generated from rswag request specs. Swagger UI at `/api-docs` and JSON at `/api-docs/v1/openapi.json` are available in development and test.

### Changed

- Registration HTTP handling now lives in `app/controllers/api/v1`. HTML and JSON controllers share registration operations.
- Generated Swagger files are ignored by Git. Follow the [generation instructions](README.md#json-api-and-swagger) after checkout and whenever the API contract changes.
