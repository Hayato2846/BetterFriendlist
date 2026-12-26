"""Local BetterFriendlist inventory. Only explicit coordination commands write files."""

import argparse
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


def check_git_environment():
    # Git honors these over -C, including when inspecting a peer worktree.
    for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
        if key in os.environ:
            raise ValueError(f"Clear Git checkout override {key} before running this tool")


def git(repo, *args, allowed=(0,)):
    result = subprocess.run(
        ["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", str(repo), *args],
        capture_output=True, encoding="utf-8", errors="replace", timeout=15,
        env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"),
    )
    if result.returncode not in allowed:
        raise ValueError(result.stderr.strip() or f"git {args[0]} exited {result.returncode}")
    return result.stdout.rstrip("\n")


def divergence(repo, head, ref):
    if not ref:
        return None
    ahead, behind = git(repo, "rev-list", "--left-right", "--count", head + "..." + ref, "--").split()
    return dict(ahead=int(ahead), behind=int(behind))


def refs(repo, head):
    lines = git(repo, "for-each-ref", "--format=%(refname) %(objectname) %(*objectname)",
                "refs/heads/main", "refs/remotes/origin/main", "refs/tags/v*")
    commits = {line.split()[0]: line.split()[-1] for line in lines.splitlines()}
    main, origin = commits.get("refs/heads/main"), commits.get("refs/remotes/origin/main")
    tags = sorted((name[10:] for name in commits if re.fullmatch(r"refs/tags/v\d+\.\d+\.\d+", name)),
                  key=lambda tag: tuple(map(int, tag[1:].split("."))), reverse=True)
    latest = None
    if tags:
        stable = commits["refs/tags/" + tags[0]]
        latest = dict(tag=tags[0], head=stable, vsMain=divergence(repo, stable, main))
    # Prefer the newer ancestor if a release has advanced beyond local main.
    merged = set(git(repo, "tag", "--merged", head).splitlines())
    tag = next((name for name in tags if name in merged), None)
    base = None
    if main or origin:
        base = git(repo, "merge-base", head, main or origin, allowed=(0, 1)) or None
    if tag:
        ancestor = commits["refs/tags/" + tag]
        if not base or not divergence(repo, base, ancestor)["ahead"]:
            base = ancestor
        elif ancestor != base:
            tag = None
    return dict(main=main, originMain=origin, latestStable=latest, base=dict(head=base, tag=tag))


def worktrees(repo):
    rows = []
    for block in git(repo, "worktree", "list", "--porcelain", "-z").strip("\0").split("\0\0"):
        data = {field.partition(" ")[0]: field.partition(" ")[2] for field in block.split("\0")}
        if "bare" not in data:
            rows.append(dict(path=str(Path(data["worktree"]).resolve()), head=data["HEAD"],
                             branch=data.get("branch", "").removeprefix("refs/heads/") or None,
                             locked="locked" in data, prunable="prunable" in data))
    return rows


def inspect_tree(row, info):
    path = Path(row["path"])
    try:
        # Never let a missing worktree fall through to a containing Git repository.
        if not (path / ".git").exists():
            raise ValueError(f"Missing worktree or .git at {path}")
        changes = []
        fields = iter(git(path, "status", "--porcelain=v1", "-z", "-uall").rstrip("\0").split("\0"))
        for field in fields:
            if not field:
                continue
            xy = field[:2]
            changes.append(dict(path=field[3:], xy=xy))
            if "R" in xy or "C" in xy:
                changes.append(dict(path=next(fields), xy=xy))
        toc = path / "BetterFriendlist.toc"
        version = re.search(r"^## Version:[ \t]*(.+)", toc.read_text(
            encoding="utf-8-sig", errors="replace"), re.MULTILINE) if toc.is_file() else None
        row.update(dirty=bool(changes), changes=changes, tocVersion=version[1].strip() if version else None)
        row["vsMain"] = divergence(path, row["head"], info["main"])
        row["vsOriginMain"] = (row["vsMain"] if info["main"] == info["originMain"]
                               else divergence(path, row["head"], info["originMain"]))
        row["action"] = "review" if changes or (row["vsMain"] or {}).get("ahead") else "reference"
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        row.update(error=str(exc), action="needs decision")


def normalize(path):
    path = path.strip().replace("\\", "/")
    if (not path or "//" in path or re.search(r'[:*?"<>|\x00-\x1f]', path)
            or any(part in ("", ".", "..") or part.endswith((" ", ".")) for part in path.rstrip("/").split("/"))):
        raise ValueError(f"Use literal repository-relative files or directories ending in /: {path!r}")
    return path


def matches(a, b):
    a, b = a.casefold(), b.casefold()
    return a == b or (a.endswith("/") and b.startswith(a)) or (b.endswith("/") and a.startswith(b))


def owner(repo):
    return hashlib.sha256(os.path.normcase(str(repo)).encode()).hexdigest() + ".json"


def read_record(path):
    if path.stat().st_size > 1024 * 1024:
        raise ValueError("Oversized workflow record")
    record = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(record, dict) or record.get("schemaVersion") != 1:
        raise ValueError("Unsupported workflow record")
    return record


def load_handoffs(folder, trees, warnings):
    rows = []
    for path in sorted(folder.glob("*.json")):
        try:
            row = read_record(path)
            if path.name != owner(row["repo"]) or not isinstance(row["files"], list) or not row["files"]:
                raise ValueError("Invalid handoff ownership or files")
            branch = row["branch"]
            if branch is not None and not (isinstance(branch, str) and branch.strip()):
                raise ValueError("Invalid handoff branch")
            if not all(isinstance(row[k], str) and row[k].strip()
                       for k in ("taskId", "scope", "nextStep", "head")) or row["status"] not in STATUSES:
                raise ValueError("Invalid handoff fields")
            row["files"] = [normalize(f) for f in row["files"]]
            age = (datetime.now(timezone.utc) - datetime.fromisoformat(row["updatedUtc"])).total_seconds()
            tree = next((t for t in trees if Path(t["path"]) == Path(row["repo"])), None)
            reasons = []
            if not tree or tree.get("error") or not (Path(tree["path"]) / ".git").exists():
                reasons.append("worktree unavailable")
            elif tree["head"] != row["head"] or tree["branch"] != row["branch"]:
                reasons.append("checkout changed")
            if age > 86400 or age < -60:
                reasons.append("expired or future timestamp")
            row.update(stale=bool(reasons), reasons=reasons)
            rows.append(row)
        except (ValueError, KeyError, TypeError, AttributeError, OSError) as exc:
            warnings.append(f"{path}: {exc}")
    return rows


STATUSES = ("active", "blocked", "paused", "done")


@contextmanager
def claim_lock(folder):
    # OS locks are released even if the writer exits during the update.
    with (folder / ".claim.lock").open("a+b") as lock:
        try:
            if os.name == "nt":
                import msvcrt
                msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                import fcntl
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError as exc:
            raise ValueError(f"Cannot lock handoffs, retry after concurrent writes: {exc}") from exc
        yield


def save_handoff(args, folder, tree, trees):
    if tree.get("error"):
        raise ValueError(tree["error"])
    if not args.task or not re.fullmatch(r"[a-zA-Z0-9._-]{1,100}", args.task) or not (args.next or "").strip():
        raise ValueError("Specify -TaskId (letters, digits, dot, underscore or dash) and -NextStep")
    if folder.resolve() != folder or any(Path(t["path"]) in folder.parents for t in trees):
        raise ValueError("Choose a hub outside checkouts with no redirected workflow directories")
    folder.mkdir(parents=True, exist_ok=True)
    # Serialize the collision check and atomic publish across parallel chats.
    with claim_lock(folder):
        trees = worktrees(args.repo)
        if not any(t["head"] == tree["head"] and t["branch"] == tree["branch"] and
                   Path(t["path"]) == args.repo for t in trees):
            raise ValueError("Checkout changed during scan. Refresh context before updating.")
        warnings = []
        rows = load_handoffs(folder, trees, warnings)
        if warnings:
            raise ValueError("Check invalid handoff before writing: " + warnings[0])
        old = next((r for r in rows if Path(r["repo"]) == args.repo), None)
        if args.action == "claim":
            if old and old["status"] != "done" and not (old["stale"] and args.replace == old["taskId"]):
                raise ValueError(f"Already claimed by {old['taskId']}. Update it or explicitly replace a stale task.")
            scope, files = args.scope, args.file
        else:
            if not old or old["taskId"] != args.task or old["status"] == "done" or old["branch"] != tree["branch"]:
                raise ValueError("No matching open task in this worktree and branch")
            if not args.status or args.replace:
                raise ValueError("Update needs -Status and does not accept -ReplaceTaskId")
            scope, files = args.scope or old["scope"], args.file or old["files"]
        if not (scope or "").strip() or not files:
            raise ValueError("Specify -Scope and -Files")
        status = args.status or "active"
        for other in rows:
            if other is old or other["stale"] or other["status"] == "done" or status == "done":
                continue
            if other["taskId"] == args.task or any(matches(f, o) for f in files for o in other["files"]):
                raise ValueError(f"Task or file collision with {other['taskId']} in {other['repo']}")
        record = dict(schemaVersion=1, repo=str(args.repo), head=tree["head"], branch=tree["branch"],
                      taskId=args.task, scope=scope, files=files, status=status, nextStep=args.next,
                      updatedUtc=datetime.now(timezone.utc).isoformat())
        temp = tempfile.NamedTemporaryFile(dir=folder, delete=False, mode="w", encoding="utf-8")
        try:
            with temp:
                json.dump(record, temp, indent=2)
            os.replace(temp.name, folder / owner(args.repo))
        finally:
            Path(temp.name).unlink(missing_ok=True)


def evidence(workflow, repo, warnings):
    # A client hash plus the timestamp and attempt ID can exceed Windows MAX_PATH.
    # Keep the regular checkout paths in the records and in the comparison below.
    if os.name == "nt" and workflow.is_absolute() and len(workflow.drive) == 2:
        workflow = Path("\\\\?\\" + str(workflow))
    qa, focused, deployments = None, [], []
    for path in (workflow / "checks").glob("*.json"):
        try:
            row = read_record(path)
            if Path(row["repository"]) == repo and row["operation"] == "ReadyForQA":
                qa = row
        except (ValueError, KeyError, TypeError, OSError) as exc:
            warnings.append(f"{path}: {exc}")
    for path in (workflow / "focused-tests").glob("*.json"):
        try:
            row = read_record(path)
            if Path(row["repository"]) == repo and row["status"] == "passed":
                focused.append({k: row[k] for k in ("branch", "gitSha", "timestampUtc", "fingerprint", "tests")})
        except (ValueError, KeyError, TypeError, OSError) as exc:
            warnings.append(f"{path}: {exc}")
    for directory in sorted((workflow / "deployments").glob("*/*")):
        path = max(directory.glob("*.json"), default=None)
        if path:
            try:
                row = read_record(path)
                deployments.append({k: row.get(k) for k in (
                    "client", "clientRoot", "sourcePath", "branch", "gitSha", "dirty", "mode", "timestampUtc",
                    "status", "payloadFingerprint", "qaRunId")})
            except (ValueError, OSError) as exc:
                warnings.append(f"{path}: {exc}")
    focused = sorted(focused, key=lambda x: str(x["timestampUtc"]), reverse=True)[:3]
    for row in [qa, *focused, *deployments]:
        if row is not None:
            row.update(historical=True, verification="unverified")
    return qa, focused, deployments


def references(repo, root, warnings):
    helper = Path(__file__).with_name("bfl_wow_ui.py")
    if not helper.is_file():
        helper = Path.home() / ".codex/skills/wow-ui-retail/scripts/bfl_wow_ui.py"
    if not helper.is_file() or not (root / "references").is_dir():
        warnings.append("WoW source status unavailable (missing helper or references folder)")
        return None
    try:
        proc = subprocess.run([sys.executable, "-B", str(helper), "status", "--json", "--repo", str(repo),
                               "--references", str(root / "references")], capture_output=True,
                              encoding="utf-8", errors="replace", timeout=20)
        result = json.loads(proc.stdout)
        if proc.returncode or result["failed"]:
            warnings.append(f"WoW source status failed for {result['failed']} source(s), exit {proc.returncode}")
        return result
    except (ValueError, KeyError, TypeError, OSError, subprocess.TimeoutExpired) as exc:
        warnings.append(f"WoW source status unavailable: {exc}")
        return None


def overlaps(trees, files, handoffs):
    paths = defaultdict(list)
    for tree in trees:
        for change in tree.get("changes", []):
            paths[change["path"].casefold()].append(dict(repo=tree["path"], **change))
    result = []
    active = [r for r in handoffs if not r["stale"] and r["status"] != "done"]
    for rows in paths.values():
        path = rows[0]["path"]
        tasks = [r["taskId"] for r in active if any(matches(path, f) for f in r["files"])]
        # A case-only rename contributes two Git paths in a single checkout.
        count = len({r["repo"] for r in rows})
        if (not files and (count > 1 or tasks)) or any(matches(path, f) for f in files):
            result.append(dict(path=path, worktreeCount=count, changes=rows, tasks=tasks))
    for f in files:
        tasks = [r["taskId"] for r in active if any(matches(f, o) for o in r["files"])]
        if tasks and f.casefold() not in paths:
            result.append(dict(path=f, worktreeCount=0, changes=[], tasks=tasks))
    return result


def snapshot(args):
    check_git_environment()
    repo = args.repo
    if not (repo / "BetterFriendlist.toc").is_file() or Path(git(repo, "rev-parse", "--show-toplevel")).resolve() != repo:
        raise ValueError(f"Expected a BetterFriendlist checkout root at {repo}")
    version = re.search(r"^## Version:\s*(.+)", (repo / "BetterFriendlist.toc").read_text(
        encoding="utf-8-sig"), re.MULTILINE)
    trees = worktrees(repo)
    current = next((t for t in trees if Path(t["path"]) == repo), None)
    if not current:
        raise ValueError("Current checkout is not registered")
    info = refs(repo, current["head"])
    guide_paths = ("AGENTS.md", ".agents/skills", "docs/DEPLOYMENT_TESTING.md", "docs/BFL_UI_CONVENTIONS.md",
                   "docs/WORKFLOW.md", "docs/decisions", "tools/hooks/README.md")
    guide_diff = set(git(repo, "ls-files", "--others", "--exclude-standard", "--", *guide_paths).splitlines())
    if info["main"]:
        guide_diff.update(git(repo, "diff", "--name-only", info["main"], "--", *guide_paths).splitlines())
    warnings = []
    with ThreadPoolExecutor(max_workers=8) as pool:
        source_status = pool.submit(references, repo, args.root, warnings)
        list(pool.map(lambda tree: inspect_tree(tree, info), trees))
    workflow = args.root / "workflow"
    folder = workflow / "handoffs"
    if args.action != "read":
        save_handoff(args, folder, current, trees)
    handoffs = load_handoffs(folder, trees, warnings)
    qa, focused, deployments = evidence(workflow, repo, warnings)
    for tree in trees:
        if tree.get("error"):
            warnings.append(f"{tree['path']}: {tree['error']}")
        elif any(r["status"] == "active" and not r["stale"] and Path(r["repo"]) == Path(tree["path"])
                 for r in handoffs):
            tree["action"] = "continue"
    return dict(schemaVersion=1, repo=str(repo), version=version[1].strip() if version else None,
                helper=str(Path(__file__).resolve()), guidanceDiff=sorted(guide_diff),
                primary={key: trees[0].get(key) for key in ("path", "branch", "head", "dirty")},
                branch=current["branch"], head=current["head"], **info, worktrees=trees,
                overlaps=overlaps(trees, args.file, handoffs), handoffs=handoffs,
                qa=qa, focusedTests=focused, deployments=deployments,
                references=source_status.result(), warnings=warnings)


def summary(data):
    trees = data["worktrees"]
    current = next(t for t in trees if t["path"] == data["repo"])
    latest, base = data["latestStable"] or {}, data["base"]
    print(f"BetterFriendlist {data['version']}  {data['branch'] or 'detached'}@{data['head'][:8]}  {data['repo']}")
    print(f"Base {base['tag'] or (base['head'] or '?')[:8]} | main {(data['main'] or '?')[:8]} | "
          f"latest {latest.get('tag', '?')} vs main {latest.get('vsMain') or '?'}")
    print(f"{len(trees)} worktrees, {sum(bool(t.get('dirty')) for t in trees)} dirty | "
          f"this checkout {len(current.get('changes', []))} changed paths | {len(data['overlaps'])} overlap/target hits")
    print("Helper", data["helper"])
    primary = data["primary"]
    if primary["branch"] != "main" or primary["dirty"]:
        print(f"Primary checkout: {primary['branch'] or 'detached'} at {primary['path']} "
              f"(dirty={primary['dirty']}). Check the intended base before starting.")
    if data["guidanceDiff"]:
        print("Guidance differs from main:", ", ".join(data["guidanceDiff"]))
    branches = {t["path"]: t["branch"] or "detached@" + t["head"][:8] for t in trees}
    hits = sorted(data["overlaps"], key=lambda h: all(c["repo"] != data["repo"] for c in h["changes"]))
    for hit in hits[:8]:
        print(" ", hit["path"], ", ".join(r["xy"] + " " + branches[r["repo"]]
                                         for r in hit["changes"]), *hit["tasks"])
    if len(hits) > 8:
        print(f"  {len(hits) - 8} more overlap/target hits. Use -Json for all paths.")
    for row in data["handoffs"]:
        if row["status"] != "done":
            print(f"{row['taskId']} ({row['status']}{', stale' if row['stale'] else ''}) "
                  f"{row['branch'] or row['repo']} {row['scope']} -> {row['nextStep']}")
    refs_status = (data["references"] or {}).get("sources", [])
    if refs_status:
        print("WoW", *[f"{r['branch']}={r.get('version','?')}/{r.get('freshness','?')}" for r in refs_status])
        for source in refs_status:
            if source.get("error"):
                print(f"  {source['branch']}: {source['error']}")
            pending = len(source.get("pending_impacts", []))
            if pending:
                print(f"  {source['branch']}: {pending} pending impact comparison(s)")
    if data["qa"] or data["focusedTests"] or data["deployments"]:
        print("Historical records only (unverified)")
        if data["qa"]:
            print("  ReadyForQA", data["qa"].get("status"), data["qa"].get("timestampUtc"), data["qa"].get("gitSha"))
            if data["qa"].get("runId"):
                print("  Run", data["qa"]["runId"], "inputs", data["qa"].get("inputFingerprint"))
            if data["qa"].get("logPath"):
                print("  QA log", data["qa"]["logPath"])
        for row in data["focusedTests"][:1]:
            print("  Focused tests passed", row["timestampUtc"], row["gitSha"])
        for row in data["deployments"]:
            print(" ", row["client"], row["clientRoot"], row["status"], row["branch"], row["timestampUtc"],
                  "QA", row.get("qaRunId") or "unlinked")
    for warning in data["warnings"]:
        print("Warning:", warning)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", type=str.lower, choices=("read", "claim", "update"))
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--file", type=normalize, action="append", default=[])
    parser.add_argument("--task")
    parser.add_argument("--scope")
    parser.add_argument("--status", type=str.lower, choices=STATUSES)
    parser.add_argument("--next")
    parser.add_argument("--replace")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    args.repo, args.root = args.repo.resolve(), args.root.resolve()
    try:
        data = snapshot(args)
        if args.json:
            print(json.dumps(data))
        else:
            summary(data)
    except (OSError, ValueError, subprocess.TimeoutExpired) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
