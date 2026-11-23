---
name: pair-code-review
description: Review a commit, a pull request, a range of commits, or uncommitted changes step by step with the user, as if pairing. Asks up front which commits (or uncommitted changes) to review, whether to explain the purpose of the changes, whether to go commit by commit or review the final state, outside-in or inside-out order, when to review tests, and whether and when to suggest improvements. Then walks through the changed components one at a time looking for bugs, vulnerabilities, missing edge cases, deprecated dependencies, architecture problems, duplication and inconsistencies with the codebase. Use when the user invokes /pair-code-review or asks to pair on a review, walk through a commit or PR together, or review changes step by step.
argument-hint: "[PR number | commit | base..tip | uncommitted]"
---

# Pair code review

Review a set of changes together with the user, one component at a time, the way two people review code side by side. Explain what you see, point out problems, and pause so the user can ask questions or steer before moving on.

## Step 1 — Choose the commits to review

Gather context before asking:

- `git status --short` — note whether there are uncommitted changes (staged, unstaged or untracked). If there are and the user picks commits, tell them the uncommitted changes are not part of the review.
- The main branch: `git symbolic-ref --short refs/remotes/origin/HEAD`, falling back to `main`, then `master`.
- The current branch, and `git log --oneline <main>..HEAD` to count the commits that are not in the main branch.
- If the current branch has an open PR, `gh pr view --json number,title,url 2>/dev/null` finds it.

If the user passed an argument, pre-select it: a number is a PR, `a..b` is a range, `uncommitted` means the uncommitted changes, anything else is a single commit. Still confirm it with the user.

Ask with `AskUserQuestion` which commits to review. Offer:

- **Last commit only** — `HEAD`.
- **All new commits on this branch** — `<main>..HEAD`, stating how many commits that is. Leave it out when the branch is the main branch or has no new commits.
- **Pick a range interactively**.
- **Pull request #N** — only when a PR was passed as an argument or found for the current branch.
- **Uncommitted changes only** — staged, unstaged and untracked changes in the working tree, compared with `HEAD`. Leave it out when the working tree is clean.

### Picking a range interactively

Print the last 30 commits as a numbered list (`git log --oneline -n 30`). Ask for the oldest commit to include, offering a few likely starting points such as the branch point, and letting the user type any hash through "Other". Then ask for the newest commit, recommending `HEAD`. The range is `<oldest>^..<newest>`.

### Pull requests

Use `gh pr view <N> --json title,body,baseRefName,headRefOid,commits,files,url` to get the description, base branch and commits. Run `git fetch origin pull/<N>/head` without checking it out, so the user's working tree is untouched. The range is `$(git merge-base origin/<base> <headRefOid>)..<headRefOid>`.

### Uncommitted changes

The base is `HEAD` (or the empty tree if the repository has no commits yet) and the tip is the working tree. There are no commits to list, so treat the changes as a single unit:

- List changed tracked files with `git diff -M --name-status HEAD`, and untracked files with `git ls-files --others --exclude-standard`. Do not stage anything or touch the index.
- Read diffs with `git diff HEAD -- <path>` and read untracked files in full, since they are entirely new.
- Read the reviewed state from the working tree instead of `git show <to>:<path>`.
- Skip the Granularity question, Step 6 and the later-commit checks in Step 7, which only apply to commits.
- Suggestions are made against the working tree and can be applied directly.

Tell the user how many files the review covers, and how many of them are untracked.

### Resolving the range

Record the **base** and **tip** commits and list the commits with `git rev-list --reverse --no-merges <base>..<tip>`. If the oldest commit is the root commit and has no parent, diff it against the empty tree (`git hash-object -t tree /dev/null`) instead of `<commit>^`. Tell the user how many commits and files the review covers.

## Step 2 — Agree how to review

Ask these questions in this order with `AskUserQuestion`. They fit in two calls: the first four questions in one, the last one in another. Recommend the first option of each unless the context suggests otherwise.

1. **Goal**
   - *Quality only* — check and improve the code.
   - *Quality and purpose* — also explain what the changes are for.
2. **Granularity** — skip this question and use the final state when there is only one commit or when reviewing uncommitted changes.
   - *Final state* — review the project as it is at the tip commit.
   - *Commit by commit* — loop from the oldest commit to the newest.
3. **Order**
   - *Outside-in* — start from entry points (docs, routes, controllers, listeners) and go deeper.
   - *Inside-out* — start from the innermost components and work up to the entry points.
4. **Tests**
   - *With each module* — review a module's tests right after the module.
   - *At the end* — review all tests after every other module.
5. **Suggestions**
   - *Suggest along the way* — propose improvements as each component is reviewed.
   - *Suggest at the end* — collect improvements and propose them after the review.
   - *Read-only* — report findings but do not propose changes.

Repeat the chosen setup back in one line, then start.

## Step 3 — Map the changes

Do this once for the final-state review, or once per commit for the commit-by-commit review, using that commit's diff.

1. List the changed files with `git diff -M --name-status <from>..<to>`.
2. Separate test files from the rest, using the project's conventions (`spec/`, `test/`, `__tests__/`, `*_spec.rb`, `*.test.ts`, `test_*.py` and so on).
3. Classify each non-test file by layer, from outermost to innermost:
   - documentation, API specs and READMEs
   - entry points: routes, controllers, GraphQL schemas and resolvers, event listeners, consumers, jobs, CLI commands, webhooks
   - application services, use cases, commands, interactors
   - domain models, policies, validators, serializers
   - persistence and integrations: repositories, queries, API clients, adapters
   - migrations, schema, configuration, dependency manifests
4. Find the dependencies between changed files: for each one, search the other changed files for the classes, modules, functions and paths it defines. Read the code rather than relying on file names alone.
5. Build the review order:
   - **Outside-in:** start with the documentation and the entry points. After each component, queue the changed components it calls, so the review goes deeper one level at a time until every reachable sub-component has been reviewed. Then review any changed files no entry point reaches, outermost first.
   - **Inside-out:** start with changed components that depend on no other changed component. Review a component only after every changed component it relies on has been reviewed. If there is a dependency cycle, say so and break it at the component with the fewest dependencies. Documentation goes last.
6. Show the user the planned order as a short numbered list, with one line per component saying why it is in that position. Adjust it if they ask.

## Step 4 — Explain the purpose (only if the user asked)

Deduce what the changes are for from:

- commit messages
- the PR title and description, when reviewing a PR
- documentation changes
- file and directory names
- the code changes themselves, especially new entry points and tests, which show intended behaviour

Explain the purpose in a few sentences: the problem being solved, the approach taken, and the user-visible effect. Name the sources you used. If the commit messages or description disagree with what the code does, point this out — it is often a sign of a bug or an unfinished change.

In the commit-by-commit review, do this at the start of every commit and relate it to the previous commits.

## Step 5 — Review each component

Work through the planned order one component at a time. For each component:

1. Read the diff (`git diff <from>..<to> -- <path>`) and enough of the file at the reviewed state (`git show <to>:<path>`) to understand the surrounding code. Do not read files from the working tree, because they may differ from the reviewed commit — except when reviewing uncommitted changes, where the working tree is the reviewed state.
2. Read the code it calls and the code that calls it, even when unchanged, to judge the change in context.
3. Look for:
   - **Bugs:** wrong logic, off-by-one errors, nil or null handling, wrong return values, race conditions, transactions that are missing or too broad, errors that are swallowed.
   - **Missing edge cases:** empty and very large inputs, invalid input, duplicates, concurrency, time zones, encodings, partial failures, retries.
   - **Vulnerabilities:** injection (SQL, shell, template), missing authentication or authorization, mass assignment, insecure deserialization, secrets in code or logs, SSRF, path traversal, unsafe redirects, missing input validation, sensitive data exposure.
   - **Deprecated dependencies and APIs:** when a dependency manifest or lockfile changes, check new and upgraded packages for deprecation, lack of maintenance or known vulnerabilities, and check the code for deprecated language or framework APIs. Use the project's tools (`bundle outdated`, `bundle audit`, `npm outdated`, `npm audit`, `pip list --outdated` and so on) when they are available, and say when a check could not be run.
   - **Architecture problems:** logic in the wrong layer, leaking abstractions, tight coupling, circular dependencies, components with too many responsibilities, breaking changes to public interfaces.
   - **Duplicated code:** search the codebase for existing helpers, services or patterns that already do what the new code does.
   - **Lack of cohesion with the codebase:** compare with sibling files for naming, structure, error handling, logging, configuration, and the libraries used for the same job. Follow the conventions in the project's `CLAUDE.md`, `AGENTS.md` or contributing guides.
   - **Code quality:** readability, naming, function size, dead code, needless complexity.
4. Report the findings for that component, each with:
   - a severity: **Critical** (bug, vulnerability or data loss), **Important** (should be fixed before merging) or **Minor** (polish)
   - the location as `path:line`
   - what is wrong and a concrete scenario where it goes wrong
   If there are no findings, say so in one line and mention what you checked.
5. If the user chose to get suggestions along the way, propose the fix as a short diff after each finding. Follow the rules in Step 7.
6. Pause. Briefly say which component comes next and wait for the user before continuing. They may ask questions, discuss a finding, ask you to apply a suggestion, or tell you to continue without pausing.

### Tests

- **With each module:** after reviewing a non-test component, find its tests by the project's naming conventions and by searching test files for the component's name. Review those tests, then look for missing tests in that component.
- **At the end:** skip the test files until every other component has been reviewed. Then review all the tests in the same order as the components they test, and look for missing tests in each component.

When reviewing tests, check that they test behaviour rather than implementation details, would fail if the code were broken, are not flaky (time, randomness, ordering, network), and follow the style of the surrounding tests.

To look for missing tests, go through the changed code of the component and check that a test covers each of these:

- **Untested behaviour:** every new or changed public method, endpoint, event handler or side effect, such as records written, messages published or emails sent.
- **Untested branches:** every side of each conditional, guard clause, early return, `case`/`switch` arm, rescue or catch block, and error path.
- **Untested edge cases:** the edge cases found while reviewing the component, plus boundaries such as empty, nil or null, zero, maximum and invalid values, duplicates, and missing permissions.

Report each missing test as a finding with the `path:line` of the untested code and the scenario a test should cover. If the user wants suggestions, propose the test following the style of the surrounding tests.

## Step 6 — Commit-by-commit loop

When reviewing commit by commit, repeat Steps 3 to 5 for each commit from the oldest to the newest. At the start of each commit, show its hash, subject and position (for example "commit 2 of 5").

Before reporting a finding, check whether a later commit in the range already fixes it (`git log --oneline <commit>..<tip> -L<start>,<end>:<path>`). If it does, mention it as fixed by that commit instead of reporting it as open.

## Step 7 — Suggesting improvements

Skip this step entirely in read-only mode: describe the problems but do not propose changes.

Before proposing a change to specific lines, check whether commits after the one being reviewed touch the same lines, with `git log --oneline <commit>..<tip> -L<start>,<end>:<path>`. If they do, base the suggestion on the version of those lines at the tip commit so that it does not conflict with them, or drop it if a later commit already addresses it.

Show each suggestion as a minimal diff against the tip commit and explain why it is better. Do not edit any files unless the user asks you to apply a suggestion. Apply suggestions only when `HEAD` is the tip commit; otherwise tell the user which branch to check out first. Never rewrite history.

If the user chose to get suggestions at the end, number all the suggestions and present them after the review, grouped by severity, so the user can pick which ones to apply.

## Step 8 — Wrap up

Finish with a short summary:

- the commits (or "uncommitted changes") and number of files reviewed
- the purpose of the changes in one sentence, if the user asked for it
- the findings grouped by severity, with `path:line` for each
- untested behaviour
- checks that could not be run, such as dependency audits that need network access
- the suggestions, when the user chose to get them at the end
- an overall verdict: ready to merge, merge after fixing the Important and Critical findings, or needs rework
