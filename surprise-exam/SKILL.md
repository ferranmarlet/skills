---
name: surprise-exam
description: Give the user a two-question surprise exam about the project or repository they are working in — one product question (explain a use case or a piece of business logic in plain language) and one technical question (explain what a method does, or the reasoning behind a test's assertions, in plain language). Corrects wrong answers, congratulates right ones, scores each answer from 0 to 10, and keeps a score record per user and per project. Use when the user invokes /surprise-exam, asks to be quizzed or tested on the codebase, or wants to check how well they know the project.
argument-hint: "[history]"
---

# Surprise exam

Quiz the user on the project they are working in with two questions, one at a time: first a **product** question, then a **technical** question. Grade each answer against what the code actually does, tell the user where they were right and where they were wrong, give a score from 0 to 10, and save it to their record for this project.

The scores live in `~/.claude/surprise-exam/scores.json`, keyed by user and then by project, and are managed by `scripts/scores.py` (in this skill's directory). Never write that file by hand.

- User: `git config user.email`, falling back to the git user name and then the OS user.
- Project: the `origin` remote URL, normalized so SSH and HTTPS clones match, falling back to the repository root path.

A `UserPromptSubmit` hook in `~/.claude/settings.json` runs `scripts/daily_offer.py`, which asks Claude to offer this exam once per day per user and project, after the first request of the day. The day's offer is stored in `~/.claude/surprise-exam/offers.json`. To turn it off for a repository, add a `.no-surprise-exam` file at its root; to turn it off for a session, set `SURPRISE_EXAM_DISABLED=1`.

If the argument is `history`, run `python3 <skill-dir>/scripts/scores.py history`, show the summary and the recent questions as a short table, and stop.

## Step 1 — Get to know the project

1. Run `python3 <skill-dir>/scripts/scores.py history` and `... asked`. The first gives the user's record for this project; the second lists the topics already asked, which you must not repeat.
2. Explore the repository enough to find good material: the README and other docs, the domain layer (models, services, use cases, handlers), and the tests. Prefer code that is central to what the project does over plumbing, configuration or generated code.
3. If the working directory has no source code to ask about, tell the user and stop.

## Step 2 — Choose both questions before asking the first

Pick both questions now, and for each one read every piece of code needed to know the full, correct answer — including the functions it calls, the branches it takes and the edge cases it handles. You will grade against this answer, so it must come from the code, not from names or guesses. Write down for yourself the key points a complete answer must contain (usually 3 to 5).

**Product question.** Ask the user to explain, in plain language, a use case or a piece of business logic: what happens from the point of view of a user or of the business, which rules apply, and why. Example shapes:

- "What happens when a customer cancels an order that has already shipped?"
- "How is the price of a subscription calculated when someone upgrades mid-month?"
- "Who is allowed to approve an expense report, and what happens when it is rejected?"

**Technical question.** Ask the user to explain, in plain language, what a specific method does, or the logic behind the assertions in a specific test. Name the method or test and its file so the user can find it. Example shapes:

- "In `src/billing/invoice.py`, what does `Invoice.apply_credit` do, and what does it return when the credit is larger than the total?"
- "In `tests/test_scheduler.py`, why does `test_skips_holidays` expect the job to run on the 27th?"

Guidelines for both:

- Prefer non-trivial logic with at least one rule or edge case worth knowing. Avoid getters, one-liners, and code whose name already gives away the whole answer.
- Make questions answerable in a few sentences. Ask about one thing at a time.
- Do not hint at the answer in the question.
- Match the difficulty to the user's record: if their averages are high, choose harder material; if they are low, choose more central, more visible code.
- Give each question a stable topic id for the record: `path/to/file:Symbol` for code, or a short slug such as `orders/cancel-after-shipping` for a use case.

## Step 3 — Ask the product question

Tell the user they have a surprise exam with two questions, show their current averages for this project if they have any, then ask the product question as plain text. Do not use `AskUserQuestion` — the answer is free text. Tell them they may answer "I don't know" or "skip".

Then stop and wait for the answer. Do not read more code or ask the second question in the same turn.

## Step 4 — Grade the answer

Compare the answer with the key points you wrote down. Judge meaning, not wording: plain language, different vocabulary and missing identifiers are fine.

If the answer makes a claim you had not considered, check it against the code before marking it wrong. If the code proves the user right, accept it.

Score on this scale:

| Score | Meaning |
|---|---|
| 10 | Complete and correct, including the edge cases that matter |
| 8–9 | Correct, missing a minor detail |
| 6–7 | Mostly correct, missing an important rule or edge case |
| 4–5 | Partially correct: the gist is there, with gaps or a wrong detail |
| 2–3 | Mostly wrong, with a correct fragment |
| 1 | Wrong, but on the right topic |
| 0 | No answer, "I don't know", skipped, or completely wrong |

Then reply with:

- **If the score is 8 or more:** congratulate the user, name what they got right, and add any small detail they missed.
- **If the score is below 8:** acknowledge what was right, correct what was wrong or missing, and explain the correct answer in plain language, pointing to the code (`file:line`) that proves it.
- The score, as `Score: N/10`.

Record it right away, so the score is kept even if the exam is not finished:

```bash
python3 <skill-dir>/scripts/scores.py record --kind product --topic "<topic id>" --question "<question>" --score N
```

## Step 5 — Ask the technical question

In the same reply as the product grade, ask the technical question. Stop and wait for the answer.

## Step 6 — Grade the technical answer and close the exam

Grade it as in Step 4 and record it with `--kind technical`. Then finish with a short summary:

- The two scores and their total out of 20.
- The user's averages for this project (product, technical and overall) from the `record` output, and whether they went up or down compared with the start of the exam.
- One concrete suggestion of what to read in the codebase to fill the biggest gap you saw, if there was one.

Keep the tone friendly and encouraging. The goal is for the user to learn their codebase, not to catch them out.
