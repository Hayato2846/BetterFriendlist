"""Read-only checks on project procedures, links and optional installed skills."""
import argparse
import json
from pathlib import Path
import re

FEATURE = Path(".agents/skills/bfl-feature")
COMPANIONS = ("betterfriendlist", "bfl-settings", "perfy-wow-profiling", "wow-ui-retail", "wow-ui-classic")
PROCEDURES = ("changelog-release", "deployment", "development", "performance", "settings-windows",
              "visual-ui", "workflows", "worktree", "wow-ui")
STALE = re.compile(
    r"default target is retail|use `(?:-Client )?all` when|Deploy All` when|also requires `forever`|"
    r"shared release/package QA uses `-Client all`|Forever beta currently uses the `classic_beta`|"
    r"update both TOCs|PackageCheck\.ps1` to sync|immediately re-instrument|immediately re-sync `!!!Perfy`|"
    r"docs/QUICK_REFERENCE\.md|do not promote .*or increment either TOC", re.I)


def inspect(path):
    if not path.is_file():
        return [f"Missing guidance: {path}"]
    text = path.read_text(encoding="utf-8-sig")
    errors = []
    if path.name == "SKILL.md" and not re.match(
            rf"^---\nname: {re.escape(path.parent.name)}\ndescription: [^\n]+\n---", text):
        errors.append(f"{path}: check the skill's name and description")
    for number, line in enumerate(text.splitlines(), 1):
        for link in re.findall(r"\[[^\]]+\]\(([^)]+)\)", line):
            target = link.split("#", 1)[0]
            if target and "://" not in target and not (path.parent / target).is_file():
                errors.append(f"{path}:{number}: missing link {target}")
        if STALE.search(line):
            errors.append(f"{path}:{number}: stale guidance {STALE.search(line)[0]!r}")
    return errors


def check(repo, skills=None):
    guide = repo / FEATURE
    documents = [repo / "AGENTS.md", guide / "SKILL.md", repo / "docs/BFL_UI_CONVENTIONS.md",
                 repo / "docs/DEPLOYMENT_TESTING.md", repo / "docs/WORKFLOW.md", repo / "docs/decisions/README.md"]
    documents.extend(guide / "references" / f"{name}.md" for name in PROCEDURES)
    documents.extend([repo / "docs/decisions/discord-release.md", repo / "docs/decisions/triage.md",
                      repo / "tools/hooks/README.md"])
    if skills:
        for name in COMPANIONS:
            documents.append(skills / name / "SKILL.md")
            documents.extend((skills / name / "references").glob("*.md"))
    errors = [problem for doc in documents for problem in inspect(doc)]
    for doc in documents:
        if doc.is_file() and (doc.is_relative_to(repo) or doc.name == "SKILL.md"):
            for target in re.findall(r"`((?:tools|docs)/[\w./-]+\.(?:md|ps1|py|lua))(?:#[^` ]*)?`",
                                     doc.read_text(encoding="utf-8-sig")):
                # The personal skill also lists optional, historical local references.
                if not doc.is_relative_to(repo) and target in {
                    "docs/ARCHITECTURE.md", "docs/API_REFERENCE.md", "docs/EVENT_FLOW.md",
                    "docs/CLASSIC_SCROLLFRAME_SPEC.md", "docs/UI_CONVENTIONS.md",
                }:
                    continue
                if not (repo / target).is_file():
                    errors.append(f"{doc}: missing referenced file {target}")
    return errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skills", type=Path)
    options = parser.parse_args()
    print(json.dumps({"problems": check(Path(__file__).resolve().parents[1], options.skills)}))
