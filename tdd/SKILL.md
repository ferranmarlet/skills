---
name: tdd
description: Implement a feature or fix a bug using strict test-driven development (red-green-refactor), one failing test at a time, pausing for the user's review after each red step. Use when the user invokes /tdd, or says things like "use TDD", "do this test-first", "write the test first", "red-green-refactor", or asks to drive an implementation from tests.
---

# Test-Driven Development

Drive the change with a strict red → green → refactor loop. Each cycle adds exactly one behaviour, proven by one new failing test. The point of the discipline is that every line of production code exists because a test demanded it, and that every test has been seen to fail — a test that was never red might not be testing anything.

## 0. Set up

1. **Find the test command.** Read the project's `AGENTS.md`, `CLAUDE.md`, `package.json` scripts, `Makefile`, `pyproject.toml`, etc. to learn how unit tests run and how to run a single test file (e.g. `pnpm test:unit -- path/to/file.test.ts`, `pytest path::test_name`). Prefer running only the relevant test file during the loop — it's faster and keeps the output readable. Ask only if you genuinely can't tell.
2. **Follow local conventions.** Look at nearby existing tests: framework, file location and naming, `describe`/`it` style, how mocks and fixtures are built. New tests should look like they belong there.
3. **Understand the target.** Read the code you're about to change (or the code that will call the new code) so the tests target the right public interface.
4. **Draft a test list.** Write a short ordered list of behaviours to cover, simplest first (happy path → edge cases → errors). Share it with the user as a plan; it's a living list — add items as you discover them during the loop.

## 1. Red — write one failing test

- Write **one** test for the next behaviour on the list. Test observable behaviour through the public interface, not implementation details.
- If the test needs a function/class that doesn't exist yet, it's fine to add the bare minimum stub (signature only, throwing or returning nothing) so the test compiles and fails on the assertion rather than on an import or type error.
- Run the test and confirm it fails **for the right reason** — the assertion fails because the behaviour is missing, not because of a typo, bad import, or broken setup. If it fails for the wrong reason, fix the test and rerun. If it unexpectedly passes, the behaviour already exists or the test is wrong: tell the user and investigate before moving on.

### Checkpoint — pause after every red

Stop and show the user:
- the test you wrote (code),
- the relevant failure output (trimmed to the essential lines),
- one sentence on what you plan to implement to make it pass.

Then wait for their go-ahead. The user may tweak the test, reorder the list, or redirect — that's the purpose of this pause. Don't write production code until they reply.

## 2. Green — make it pass with the minimum code

- Write the simplest production code that makes the failing test pass. Hard-coding or a naive implementation is fine if that's all the current tests demand; later tests will force generalisation. Resist implementing behaviours that aren't tested yet — add them to the test list instead.
- Run the test file. All tests in it must pass. If something else broke, fix it before continuing.

## 3. Refactor — clean up while green

- Improve naming, remove duplication (in both production and test code), and simplify — without changing behaviour.
- Rerun the tests after refactoring; they must stay green. Skip this step if there's nothing worth changing — don't invent churn.

Then tick the behaviour off the list and go back to **Red** for the next one.

## Finishing

When the test list is done:
1. Run the project's full unit test suite (not just the file) to catch regressions elsewhere.
2. Run the type checker / linter if the project has one.
3. Summarise for the user: the behaviours covered (one line each), files changed, and the final test results. Mention anything you deliberately left out or added to the list but didn't implement.

## Things to avoid

- Writing several tests before any implementation, or implementing more than one behaviour per cycle.
- Writing production code that no failing test asked for.
- Changing a test to make it pass rather than fixing the code (unless the test itself was wrong — then say so explicitly).
- Skipping the "watch it fail" step because the failure seems obvious.
