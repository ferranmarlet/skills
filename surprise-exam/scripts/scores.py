#!/usr/bin/env python3
"""Keep surprise-exam scores per user and per project.

Records live outside any repository, in $SURPRISE_EXAM_HOME (default
~/.claude/surprise-exam/scores.json), so they are never committed by accident.

Usage:
  scores.py whoami
  scores.py history  [--user U] [--project P]
  scores.py asked    [--user U] [--project P]
  scores.py record   --kind product|technical --topic T --question Q --score N [--user U] [--project P]
"""

import argparse
import getpass
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

KINDS = ("product", "technical")


def scores_file() -> Path:
    home = os.environ.get("SURPRISE_EXAM_HOME") or Path.home() / ".claude" / "surprise-exam"
    return Path(home) / "scores.json"


def git(*args: str) -> str:
    try:
        return subprocess.run(
            ["git", *args], capture_output=True, text=True, check=True
        ).stdout.strip()
    except (subprocess.CalledProcessError, FileNotFoundError):
        return ""


def current_user() -> str:
    return git("config", "user.email") or git("config", "user.name") or getpass.getuser()


def normalize_remote(url: str) -> str:
    """Make SSH and HTTPS clones of the same repository map to the same project."""
    url = re.sub(r"^[a-z+]+://", "", url)
    url = re.sub(r"^[^@/]+@", "", url)
    url = url.replace(":", "/", 1) if "/" not in url.split(":", 1)[0] else url
    return re.sub(r"\.git$", "", url).rstrip("/")


def current_project() -> str:
    remote = git("remote", "get-url", "origin")
    if remote:
        return normalize_remote(remote)
    return git("rev-parse", "--show-toplevel") or os.getcwd()


def load() -> dict:
    path = scores_file()
    if not path.exists():
        return {"users": {}}
    return json.loads(path.read_text())


def save(data: dict) -> None:
    path = scores_file()
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as tmp:
        json.dump(data, tmp, indent=2, ensure_ascii=False)
        tmp.write("\n")
    os.replace(tmp.name, path)


def exams_for(data: dict, user: str, project: str) -> list:
    return data["users"].get(user, {}).get(project, {}).get("exams", [])


def summarize(exams: list) -> dict:
    summary = {"questions_answered": len(exams)}
    for kind in KINDS:
        kind_scores = [e["score"] for e in exams if e["kind"] == kind]
        summary[kind] = {
            "answered": len(kind_scores),
            "average": round(sum(kind_scores) / len(kind_scores), 1) if kind_scores else None,
            "last": kind_scores[-1] if kind_scores else None,
        }
    all_scores = [e["score"] for e in exams]
    summary["overall_average"] = round(sum(all_scores) / len(all_scores), 1) if all_scores else None
    return summary


def cmd_whoami(args) -> dict:
    return {"user": args.user, "project": args.project, "scores_file": str(scores_file())}


def cmd_history(args) -> dict:
    exams = exams_for(load(), args.user, args.project)
    return {
        "user": args.user,
        "project": args.project,
        "summary": summarize(exams),
        "recent": exams[-10:],
    }


def cmd_asked(args) -> dict:
    exams = exams_for(load(), args.user, args.project)
    return {"asked_topics": sorted({e["topic"] for e in exams})}


def cmd_record(args) -> dict:
    if not 0 <= args.score <= 10:
        sys.exit("score must be between 0 and 10")
    data = load()
    project = data["users"].setdefault(args.user, {}).setdefault(args.project, {"exams": []})
    project["exams"].append(
        {
            "date": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "kind": args.kind,
            "topic": args.topic,
            "question": args.question,
            "score": args.score,
        }
    )
    save(data)
    return {"recorded": True, "summary": summarize(project["exams"])}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    def add_identity(p):
        p.add_argument("--user", default=None)
        p.add_argument("--project", default=None)

    add_identity(sub.add_parser("whoami"))
    add_identity(sub.add_parser("history"))
    add_identity(sub.add_parser("asked"))
    record = sub.add_parser("record")
    add_identity(record)
    record.add_argument("--kind", choices=KINDS, required=True)
    record.add_argument("--topic", required=True, help="Stable id of what was asked, e.g. src/billing.py:apply_discount")
    record.add_argument("--question", required=True)
    record.add_argument("--score", type=int, required=True)

    args = parser.parse_args()
    args.user = args.user or current_user()
    args.project = args.project or current_project()
    handlers = {"whoami": cmd_whoami, "history": cmd_history, "asked": cmd_asked, "record": cmd_record}
    print(json.dumps(handlers[args.command](args), indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
