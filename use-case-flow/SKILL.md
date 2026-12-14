---
name: use-case-flow
description: Find the use case in the current project that matches a short description given by the user (e.g. "import orders from CSV", "user signup", "send invoice reminders"), then draw a simple top-to-bottom ASCII flow diagram of it — entry point, main steps, side effects — with file:line references, leaving out detailed logic. Use when the user invokes /use-case-flow, or asks to "draw", "sketch", "diagram" or "show the flow of" a feature, command, endpoint, job or use case in the codebase, or asks "how does X flow through the code?" and wants a picture rather than prose. Not for infrastructure diagrams (use infra-diagram) or for Mermaid/graphical diagrams.
argument-hint: "<description of the use case>"
---

# Use case flow

Turn a loose description ("how orders get imported") into a small ASCII diagram the user can read in ten seconds. The value is in the overview: what triggers the use case, which components it passes through, and what it reads or changes. Detailed logic (loops, calculations, validation rules) belongs in the code, not the diagram — it makes the picture too big to take in at a glance.

## Step 1 — Locate the use case

The argument is the user's description. If there is none, ask for one and stop.

1. Get the lay of the land: list the source files (`git ls-files` excluding tests, migrations, generated code and vendored code) and skim any README or architecture notes for vocabulary.
2. Look for candidates in this order, because names that match the description most often live there:
   - Explicitly named use cases / interactors / application services / commands / queries / handlers (`*use-case*`, `*UseCase`, `*Handler`, `*Command`, `*Service` in an `application` layer, and so on).
   - Entry points: HTTP routes/controllers, CLI commands, scheduled jobs, queue/event consumers, serverless handlers.
3. Match on the domain words of the description, including synonyms and other languages or tenses (e.g. "purchase" ≈ "order", "load" ≈ "import"). Grep for them in file names, class/function names and route paths.
4. Decide:
   - **One clear match** → go on, and name it in one line ("Matched `ImportOrdersFromCsv` in `src/.../import-orders-from-csv.use-case.ts`").
   - **Several plausible matches** → ask the user to pick, listing each with its file and a one-line summary. Don't guess: a diagram of the wrong flow wastes their time.
   - **No match** → say so, list the closest use cases you found, and stop.

## Step 2 — Trace the main path

Read the use case and follow it outward in both directions, but only as far as needed to name each step:

- **Upstream:** what triggers it (CLI command, route + HTTP verb, cron schedule, event). Include the wiring layer if it does something meaningful (parsing a file, validating input); skip pure pass-through.
- **Downstream:** the collaborators it calls in order — domain services, repositories, gateways, external APIs — and the side effects: database reads/writes (name the table or entity), files, messages published, HTTP calls, output printed or returned.
- Note a branch only when it changes the *flow*, not the *values*: an early exit ("merchant not found → 404"), a "skip if already processed", a transaction boundary, an async hand-off. A calculation with ifs inside it is one box, not a branch.
- Record a `path:line` for each step, pointing at the call or definition a reader would want to jump to.

Aim for 4–10 boxes. If the trace has more, group consecutive steps of the same component into one box. If it fans out into very different sub-flows, draw the main one and list the others below the diagram as candidates for their own diagram.

## Step 3 — Draw the diagram

Draw top to bottom inside a fenced code block, with plain ASCII (`+ - | v >`) so it renders the same in every terminal and font. Rules:

- One box per step. First line: the component or action in a few words. Second line (optional): the key detail — table name, route, file format.
- Arrows down between steps (`|` then `v`). Label an arrow only if what is passed along is not obvious.
- Side effects (DB, files, external services) go to the right of the step that causes them, joined with `--->`, in a box or `[brackets]`.
- Branches: a short labelled arrow to the side ending in the outcome (`-- not found --> exit`), then the main path continues down.
- Keep every line under ~90 characters and align box edges.

Under the diagram, a numbered legend maps each box to its `path:line`, one line each, so the diagram itself stays uncluttered.

Finish with at most two or three sentences pointing out anything non-obvious about the flow (e.g. "runs in one transaction", "idempotent: orders already imported are skipped"). Don't explain the code line by line — the user asked for the picture.

## Example

```
 import-orders <file.csv> (CLI)
            |
            v
+---------------------------+
| ImportOrdersFromCsv       |
| for the given file        |
+---------------------------+
            |
            v
+---------------------------+       +------------------+
| Read and parse CSV rows   | ----> | [FS] orders.csv  |
+---------------------------+       +------------------+
            |-- malformed row --> report error, continue
            v
+---------------------------+       +------------------+
| Load imported order refs  | ----> | [DB] orders      |
+---------------------------+       +------------------+
            |-- duplicate ref --> skip row
            v
+---------------------------+
| Build order               |
| (customer, lines, total)  |
+---------------------------+
            |
            v
+---------------------------+       +------------------+
| Save new orders and       | ----> | [DB] orders      |
| publish OrdersImported    |       | [Queue] events   |
+---------------------------+       +------------------+

1. src/.../import-orders.command.ts:12
2. src/.../import-orders-from-csv.use-case.ts:20
...
```

(Illustrative only — always draw from the actual code.)
