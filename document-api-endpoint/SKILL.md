---
name: document-api-endpoint
description: Generates OpenAPI 3.0 YAML documentation for an API endpoint defined in a *.route.ts file. Inspects the route, its middlewares, schema, controller, handler, and tests to produce a complete swagger doc.
argument-hint: [path/to/endpoint.route.ts]
---

## Instructions

Your task is to generate an OpenAPI 3.0 YAML documentation file for an API endpoint in this project.

Follow these steps in order:

---

### Step 1 — Identify the route file

If the user provided a file path as an argument, use that file. Otherwise:

1. Check uncommitted changes: run `git diff --name-only HEAD` and `git status --short`. Look for any file whose name ends in `.route.ts` among the added or modified files.
2. If nothing found, check recent commits on the current branch that have not been merged to `main`: run `git log main..HEAD --name-only --pretty=format:""`. Look for a `.route.ts` file.

Read the identified `.route.ts` file to understand:
- The HTTP method and URL path (e.g., `router.post('/v3/subscriptions/check', ...)`)
- All middlewares applied (in order)
- The controller class being used

---

### Step 2 — Check for `validatePayload` middleware

If the route uses `validatePayload(someSchema)`:
- Find and read the imported `*.schema.ts` file.
- Extract all fields defined in the Joi schema, noting which are `.required()` and which are `.optional()`.
- Note their types (string, number, boolean, etc.) and any format hints (e.g., `Joi.string().email()` → `format: email`).
- Note whether the schema validates `body`, `params`, or `query`.

---

### Step 3 — Check for authentication middleware

If the route uses any middleware whose name suggests auth (e.g., `authRequired`, `authRequiredMiddleware`, `jwtAuth`, `requireAuth`, or similar):
- The endpoint requires a JWT Bearer token in the `Authorization` header.
- Mark `security: - BearerAuth: []` in the YAML output.

---

### Step 4 — Check for other middlewares

Look for any other middlewares such as:
- Rate limiting (note it as a comment or description detail)
- Role checks or permission guards (note any access restrictions)
- Any other notable middleware that affects request/response behavior

---

### Step 5 — Understand the response structure

1. Read the controller file referenced in the route. Look at what `res.status(...).json(...)` calls it makes.
2. Find the handler file the controller depends on (typically imported from a `*.handler.ts` file). Read it to understand the return type or response shape.
3. Search for test files related to the controller or handler (e.g., files matching `*.controller.spec.ts`, `*.handler.spec.ts`, `*.controller.test.ts`, `*.handler.test.ts` in the same context). Use response examples from tests to enrich the YAML `schema` definitions.
4. Note all success HTTP status codes used (200, 201, etc.) and the shape of the JSON response for each.

---

### Step 6 — Identify possible errors

1. Look at every `res.status(...).json(...)` call in the controller where the status code is outside 2XX (400, 401, 403, 404, 409, 422, 429, 500, etc.). Record the status code and the error message/shape.
2. Look through the handler and any domain classes it calls for `throw` statements or custom error classes. Note the error type and what HTTP code it maps to.
3. If a `validatePayload` middleware is present, a `400` for payload validation failure should always be included.
4. If auth middleware is present, a `401` for missing or invalid token should always be included.

---

### Step 7 — Write the YAML documentation file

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
