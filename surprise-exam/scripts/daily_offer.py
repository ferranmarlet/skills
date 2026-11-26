#!/usr/bin/env python3
"""UserPromptSubmit hook: once per day per user and project, ask Claude to offer a surprise exam.

Skips folders that are not git repositories (without counting them as today's offer),
repositories with a `.no-surprise-exam` file at their root, and sessions with
SURPRISE_EXAM_DISABLED set. Never fails the prompt: any error exits silently.
"""

import json
import os
import sys
from datetime import date
from pathlib import Path

import scores

OPT_OUT_FILE = ".no-surprise-exam"

OFFER = (
    "Daily surprise exam: after you have fully handled the user's current request, "
    "offer them a surprise exam about this project in one short line at the end of your reply "
    "(two questions, one product and one technical, scored 0-10, using the `surprise-exam` skill). "
    "If they accept, run the skill. If they decline or ignore it, do not offer it again today. "
    "If this repository has no source code worth asking about, do not offer it."
)


def offers_file() -> Path:
    return scores.scores_file().with_name("offers.json")


def already_offered_today(user: str, project: str) -> bool:
    path = offers_file()
    if not path.exists():
        return False
    offers = json.loads(path.read_text())
    return offers.get(user, {}).get(project) == date.today().isoformat()


def mark_offered_today(user: str, project: str) -> None:
    path = offers_file()
    offers = json.loads(path.read_text()) if path.exists() else {}
    offers.setdefault(user, {})[project] = date.today().isoformat()
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(offers, indent=2, ensure_ascii=False) + "\n")


def main() -> None:
    if os.environ.get("SURPRISE_EXAM_DISABLED"):
        return
    payload = json.load(sys.stdin)
    os.chdir(payload.get("cwd") or os.getcwd())

    repo_root = scores.git("rev-parse", "--show-toplevel")
    if not repo_root or (Path(repo_root) / OPT_OUT_FILE).exists():
        return

    user, project = scores.current_user(), scores.current_project()
    if already_offered_today(user, project):
        return
    mark_offered_today(user, project)

    if payload.get("prompt", "").lstrip().startswith("/surprise-exam"):
        return
    print(json.dumps({"hookSpecificOutput": {"hookEventName": "UserPromptSubmit", "additionalContext": OFFER}}))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
