---
name: document-api-endpoint
description: Generates OpenAPI documentation for one or more HTTP API endpoints in any language or framework. Traces the route, its middleware, validation, auth, handler code, error handling and tests, follows the project's existing API doc conventions, and asks the user about anything the code does not settle. Use when the user asks to document an endpoint, or to write or update its OpenAPI or Swagger docs.
argument-hint: "[route file, handler, or \"METHOD /path\"]"
---

# Document an API endpoint

Produce OpenAPI documentation that matches what the endpoint actually does. Every documented field, status code and auth requirement must come from the code, its tests or the user's answers.

## How to work with the user

Ask the user whenever the answer changes the result and the project does not settle it. There are three checkpoints:

- **Step 1:** confirm the project conventions and where the docs will go.
- **Step 2:** confirm which endpoint to document, if it is unclear.
- **Step 6:** resolve what the code left open.

Group related questions into one message, offer the options you found, and recommend one when the evidence favors it. Don't ask about anything you can read from the project. If the user declines to answer, use the recommended option and list it as an assumption in the final report.

## Step 1 — Learn the project's conventions

Find out how this project builds and documents its API:

1. **Stack:** identify the language and web framework from the manifest files (for example `package.json`, `pyproject.toml`, `go.mod`, `pom.xml`, `Gemfile` or `composer.json`) and from the code. In a monorepo, work in the package that owns the endpoint.
2. **Existing docs:** search for OpenAPI or Swagger files (for example `openapi.*`, `swagger.*`, or YAML and JSON files containing `openapi:` or `swagger:`), and read two or three that are closest to this endpoint. Note:
   - the OpenAPI version and file format
   - whether there is one spec or one file per endpoint, plus the directory layout and file naming
   - shared components and `$ref` paths, including security schemes and error schemas
   - the style of descriptions and examples
3. **How docs are produced:** check whether the docs are generated from code, such as annotations, decorators or a framework's generated schema. Also look for project instructions on API docs, such as `CLAUDE.md`, `CONTRIBUTING.md` or the docs directory's README.

Then tell the user what you found and ask them to confirm it, or ask them to choose where the project doesn't settle it:

- **Docs generated from code:** ask whether to update the annotations in the code, which is usually right because a separate file would drift, or to write a separate OpenAPI file.
- **No existing docs:** ask for the output location, whether to create one file per endpoint or one shared spec, and the format and version. Recommend `docs/openapi/<endpoint-name>.yaml` with OpenAPI 3.0.3 unless the project's tooling needs another version.
- **Mixed conventions:** show the variants and ask which to follow.

## Step 2 — Identify the endpoint

The argument can be a file path, a handler or function name, or a method and path such as `POST /v1/orders`. If there is an argument, find the matching route definition.

Otherwise, look for route definitions the user has been working on:

1. Check uncommitted changes with `git status --short` and `git diff --name-only HEAD`.
2. Find the default branch with `git symbolic-ref --short refs/remotes/origin/HEAD`, falling back to `main` or `master`. Then check the current branch's changes with `git log <default-branch>..HEAD --name-only --pretty=format:""`.
3. Among those files, look for routes using the framework's conventions, not a fixed file name.

Ask the user to choose if you find several endpoints, nothing at all, or a match you are unsure of. When you find several, offer each one as `METHOD /path` and let them pick more than one. Repeat Steps 3–7 for each endpoint they pick.

## Step 3 — Trace the route

Read the route definition and record:

- **Method and full path:** include prefixes from mounted routers, controller-level decorators, API versioning and the server's base path. Path-level code alone often shows only part of the URL.
- **Middleware chain:** list what runs in order, including anything applied globally, at router level or by decorators, not only what is on the route itself.
- **Handler:** find the code that handles the request and the services it calls.

Note any middleware that changes the contract, such as rate limiting, permission checks, idempotency, pagination, file uploads or response wrapping.

## Step 4 — Document the request

Find how input is validated, whichever form it takes: a schema library, typed request models, annotations or manual checks in the handler. If there is no validation, infer the input from how the handler reads it, and mark it for confirmation in Step 6.

For each path, query, header, cookie and body field, record its name, type, format, whether it is required, its default, and any constraints such as enums, ranges or patterns. Also record the content type.

## Step 5 — Document auth, responses and errors

**Auth.** Read the auth implementation instead of judging from its name. Identify the actual mechanism, such as a bearer token, API key, cookie session, OAuth2 scopes, basic auth or mTLS. Also note any role or permission requirements, and whether auth is optional. Reuse an existing security scheme if the project has one.

**Success responses.** Read the handler and the services it depends on to find each 2XX status, content type, headers and body shape. Use return types, serializers and DTOs where they exist. Include any envelope added by middleware. Use tests to confirm shapes and enrich examples. Don't copy secrets, tokens or personal data from tests into examples.

**Error responses.** Collect errors from all of these places:

- explicit non-2XX responses in the handler
- exceptions thrown by the handler and the code it calls
- the framework's or project's global error handler, which often decides how an exception maps to a status code and body
- validation, auth, permission and rate-limit middleware, using the status codes they actually return
- error cases covered by tests

Document only the errors this endpoint can actually return. Don't add a standard list of status codes by default.

## Step 6 — Resolve what's still open

Before writing, ask the user about anything you couldn't determine from the code. For example:

- response shapes hidden behind untyped data or external services
- input with no validation, where the required fields are a guess
- behavior that looks like a bug, such as a test and the handler disagreeing. Ask whether to document the current or the intended behavior, and default to the current one
- endpoints that may be internal or deprecated, and whether to mark or include them
- an existing doc for this endpoint. Ask whether to update it or replace it, and recommend updating so hand-written descriptions are kept

Skip this step if nothing is open.

## Step 7 — Write the documentation

Follow the conventions confirmed in Step 1. When the project has no convention, derive the file name from the route in kebab-case (`POST /v1/order-items` becomes `order-items.yaml`), and if that file exists, add the method (`order-items-post.yaml`).

- Use the method and path in full, with path parameters as `{id}`.
- List path, query, header and cookie parameters under `parameters`. Path parameters always have `required: true`.
- Use `requestBody` for body fields, with a `required` array in the schema object.
- Include every status code you found, with a description and a schema.
- Use `$ref` only for components that exist or that you are adding. Don't reference `#/components/...` in a file that can't resolve it, unless the project's existing docs do the same.
- Set `security` at operation level when the project's docs do, or when it differs from the spec's default. Use `security: []` for a public endpoint in a spec with global security.
- Add examples only if the project's docs use them, or if they make the docs clearer.

## Step 8 — Validate and report

Validate the result with the project's own OpenAPI lint or docs build, if it has one. Otherwise, check that the file parses, and offer to run a linter such as `npx @redocly/cli lint` if the user wants it. If validation can't run, say so.

Then report:

- the path of each file written or changed
- for each endpoint: method and URL, auth, request parameters and response codes
- assumptions and open questions, including any left over from Step 6
- whether validation ran, and its result
