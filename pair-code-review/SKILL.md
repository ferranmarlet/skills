---
name: pair-code-review
description: Review a commit, a pull request, a range of commits, or uncommitted changes either step by step with the user, as if pairing, or automatically, finding and fixing problems without further input and then letting the user keep or roll back each fix. Asks up front whether the user wants to take part and which commits (or uncommitted changes) to review. When pairing, also asks whether to explain the purpose of the changes, whether to go commit by commit or review the final state, outside-in or inside-out order, when to review tests, and whether and when to suggest improvements. Goes through the changed components one at a time looking for bugs, vulnerabilities, missing edge cases, dead code, deprecated dependencies, architecture problems, duplication and inconsistencies with the codebase. Use when the user invokes /pair-code-review or asks to pair on a review, walk through a commit or PR together, review changes step by step, or review and fix changes automatically.
argument-hint: "[PR number | commit | base..tip | uncommitted]"
---

# Pair code review

Review a set of changes together with the user, one component at a time, the way two people review code side by side. Explain what you see, point out problems, and pause so the user can ask questions or steer before moving on.

The user can also choose not to take part. In that case, run the review on your own, fix what you find, and ask them to confirm the result at the end.

## Step 1 — Choose the mode and the commits to review

Gather context before asking:

- `git status --short` — note whether there are uncommitted changes (staged, unstaged or untracked). If there are and the user picks commits, tell them the uncommitted changes are not part of the review.
- The main branch: `git symbolic-ref --short refs/remotes/origin/HEAD`, falling back to `main`, then `master`.
- The current branch, and `git log --oneline <main>..HEAD` to count the commits that are not in the main branch.
- If the current branch has an open PR, `gh pr view --json number,title,url 2>/dev/null` finds it.

If the user passed an argument, pre-select it: a number is a PR, `a..b` is a range, `uncommitted` means the uncommitted changes, anything else is a single commit. Still confirm it with the user.

Ask both questions below in a single `AskUserQuestion` call, so that automatic mode needs no further input once it starts.

First, ask whether the user wants to take part in the review:

- **Take part** — review together, one component at a time, following Steps 2 to 8.
- **Run automatically** — find and fix problems without asking for input, then confirm the changes at the end. Once the range is resolved, follow [Automatic mode](#automatic-mode) instead of Steps 2 to 8.

Second, ask which commits to review. Offer:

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

## Automatic mode

Use this section only when the user chose **Run automatically** in Step 1. Do not ask anything or pause between the end of Step 1 and the confirmation at the end. When something is unclear, take the safest reasonable option and mention it in the final summary.

### Setup

Use these settings instead of asking the questions in Step 2: quality only, final state, outside-in, tests with each module. Say in one line that the automatic review is starting and what it covers.

**Choose where to apply the fixes:**

- If `HEAD` is the tip commit, or the review covers uncommitted changes, work in the current working tree. The user's existing uncommitted changes stay as they are: never stash, reset, stage or commit them.
- Otherwise, such as for a PR that is not checked out, leave the current checkout alone. Create a worktree at the tip with `git worktree add -b review-fixes/<short-tip> <temporary directory> <tip>` and work there.

**Prepare the rollback:** create a temporary directory outside the repository (`<fixes>` below) and snapshot the files before the first edit. Run this from the root of the tree being edited. It uses a copy of the index, so the user's staging area is untouched:

```bash
cp "$(git rev-parse --git-path index)" <fixes>/index 2>/dev/null
GIT_INDEX_FILE=<fixes>/index git add -A && GIT_INDEX_FILE=<fixes>/index git write-tree
```

It prints a tree hash. Keep it as the first snapshot.

**Get a baseline:** run the project's tests, linter and type checker, whichever exist, so failures that were already there are not blamed on the fixes. Then take another snapshot, so files these tools generate are not recorded as part of a fix.

### Review and fix

Map the changes as in Step 3, printing the planned order without waiting for a reply. Then review each component as in Step 5, with these differences:

- Read files from the tree being edited, so that earlier fixes are taken into account.
- Fix each finding right after reporting it, instead of suggesting a fix and pausing.
- Look for dead code explicitly: unused functions, variables, imports, parameters and files, unreachable branches, and commented-out code. Before removing anything, search the whole repository for references, including dynamic ones such as reflection, configuration, templates and public exports.

Keep each fix minimal, follow the codebase's conventions, and stay within the reviewed changes and the code they directly affect. Add a test for each bug fixed and for the missing tests found, when the project has a test suite.

Do not fix a finding, but list it as **needs a decision**, when:

- the intended behaviour is ambiguous or it is a product decision
- the fix would break a public interface, change a migration that may already have run, or upgrade a dependency to a new major version
- it needs a large redesign
- it needs action outside the code, such as rotating a leaked secret
- it is a problem that was already there, unrelated to the reviewed changes

After each fix:

1. Run the relevant tests. If the fix causes a failure that you cannot resolve, undo it and list the finding as needing a decision.
2. Take a new snapshot and save the fix as a numbered patch: `git diff --binary <previous-snapshot> <new-snapshot> > <fixes>/<n>.patch`. One patch holds one fix and its tests, so that each can be rolled back separately.

Once every component is reviewed, run the full checks again and compare them with the baseline. Record any extra correction as a numbered fix too. Never commit, push, or comment on the PR in this mode.

### Confirm the changes

Present a summary:

- **Changes made:** a numbered list matching the patch numbers, ordered by severity. One line each, with the severity, `path:line`, what was wrong and how it was fixed. Note any fix that depends on another one.
- **Needs a decision:** the findings left unfixed, and why.
- **Checks:** the results of the tests, linter and type checker compared with the baseline, and anything that could not be run.
- **Location:** the branch and worktree path, when the fixes are not in the current checkout.

If nothing was changed, say so and finish without asking for confirmation. Otherwise, ask with `AskUserQuestion`:

- **Keep all the changes**
- **Roll back some** — ask for the numbers from the list, unless the user already gave them through "Other".
- **Roll back everything**

To roll back, go from the highest number to the lowest and run `git apply -R <fixes>/<n>.patch` from the root of the tree. If a kept fix depends on one being rolled back, tell the user before going ahead. If a patch does not apply because a later fix touched the same lines, undo that fix by editing the files by hand, preserving the later fixes. Never roll back with `git checkout`, `git restore`, `git reset` or `git stash`, because they could discard the user's own changes.

After a partial rollback, run the checks again, show the updated list with the original numbers, and ask for confirmation again. Once the user confirms, leave the changes uncommitted, unless they ask for a commit, and delete the temporary patches. If everything was rolled back and a worktree was created, remove that worktree and its branch.
