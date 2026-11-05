---
name: document-api-endpoint
description: Generates OpenAPI 3.0 YAML documentation for one or more HTTP API endpoints in any language or framework. Traces the route, its middleware, validation, auth, handler code, error handling and tests. Use when the user asks to document an endpoint, or to write or update its OpenAPI or Swagger docs.
argument-hint: "[route file, handler, or \"METHOD /path\"]"
---

# Document an API endpoint

Produce OpenAPI documentation that matches what the endpoint actually does. Every documented field, status code and auth requirement must come from the code or its tests.

## Step 1 — Identify the endpoint

The argument can be a file path, a handler or function name, or a method and path such as `POST /v1/orders`. If there is an argument, find the matching route definition.

Otherwise, look for route definitions the user has been working on:

1. Check uncommitted changes with `git status --short` and `git diff --name-only HEAD`.
2. Find the default branch with `git symbolic-ref --short refs/remotes/origin/HEAD`, falling back to `main` or `master`. Then check the current branch's changes with `git log <default-branch>..HEAD --name-only --pretty=format:""`.
3. Among those files, look for routes using the framework's conventions, not a fixed file name.

If you find no endpoint, stop and say so. If you find several, repeat Steps 2–5 for each one.

## Step 2 — Trace the route

Read the route definition and record:

- **Method and full path:** include prefixes from mounted routers, controller-level decorators, API versioning and the server's base path. Path-level code alone often shows only part of the URL.
- **Middleware chain:** list what runs in order, including anything applied globally, at router level or by decorators, not only what is on the route itself.
- **Handler:** find the code that handles the request and the services it calls.

Note any middleware that changes the contract, such as rate limiting, permission checks, idempotency, pagination, file uploads or response wrapping.

## Step 3 — Document the request

Find how input is validated, whichever form it takes: a schema library, typed request models, annotations or manual checks in the handler. If there is no validation, infer the input from how the handler reads it, and list it as an assumption in the report.

For each path, query, header, cookie and body field, record its name, type, format, whether it is required, its default, and any constraints such as enums, ranges or patterns. Also record the content type.

## Step 4 — Document auth, responses and errors

**Auth.** Read the auth implementation instead of judging from its name. Identify the actual mechanism, such as a bearer token, API key, cookie session, OAuth2 scopes, basic auth or mTLS. Also note any role or permission requirements, and whether auth is optional. Reuse an existing security scheme if the project has one.

**Success responses.** Read the handler and the services it depends on to find each 2XX status, content type, headers and body shape. Use return types, serializers and DTOs where they exist. Include any envelope added by middleware. Use tests to confirm shapes and enrich examples. Don't copy secrets, tokens or personal data from tests into examples.

**Error responses.** Collect errors from all of these places:

- explicit non-2XX responses in the handler
- exceptions thrown by the handler and the code it calls
- the framework's or project's global error handler, which often decides how an exception maps to a status code and body
- validation, auth, permission and rate-limit middleware, using the status codes they actually return
- error cases covered by tests

Document only the errors this endpoint can actually return. Don't add a standard list of status codes by default.

## Step 5 — Write the YAML documentation file

Determine the output path:
- If the route path starts with `/v2/`, write to `functions/docs/endpoints/functions/v2/<kebab-case-endpoint-name>.yaml`
- If the route path starts with `/v3/`, write to `functions/docs/endpoints/functions/v3/<kebab-case-endpoint-name>.yaml`
- Otherwise, use the most appropriate existing version directory.

The kebab-case filename should be derived from the route path (e.g., `/v3/subscription-products` → `subscription-products.yaml`).

Follow exactly the OpenAPI 3.0 format used in this project. Use the examples below as reference patterns. Key rules:
- Top-level keys: `openapi: 3.0.3` and `paths:`
- Include `security: - BearerAuth: []` at the operation level when auth is required
- For path parameters, list them under `parameters:` with `in: path`, `required: true`
- For query parameters, list them under `parameters:` with `in: query`
- For request body fields, use `requestBody:` with `required:` and a `schema:` that lists all properties with their types
- Mark required fields with a `required:` array at the schema object level
- For responses, include all identified 2XX and error codes with descriptions and schemas
- For common error schemas, use `$ref: '#/components/schemas/BadRequest'`, `$ref: '#/components/schemas/Unauthorized'`, `$ref: '#/components/schemas/NotFound'` etc. when the error shape is standard
- When the response body has known properties, list them explicitly under `schema: > type: object > properties:`

**Reference YAML patterns from this project:**
```
functions/docs/endpoints/functions/v2/check-subscription.yaml
functions/docs/endpoints/functions/v3/cancel-subscription.yaml
functions/docs/endpoints/functions/v3/check-subscription.yaml
```

After writing the file, print its full path and show a summary of what was documented: endpoint URL, method, auth required, request parameters, response codes.
