"""Local-only planning, checkout and post-attachment metadata initialization."""

import argparse
from contextlib import contextmanager, nullcontext
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

from bfl_context import check_git_environment, load_handoffs


STABLE = re.compile(r"v?((?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*))")
BETA = re.compile(STABLE.pattern + r"-beta([1-9][0-9]*)")
TOC = re.compile(r"BetterFriendlist\.toc|(!?BetterFriendlist_[A-Za-z0-9_-]+)/\1\.toc")
VERSION_LINE = re.compile(r"(?mi)^(##[ \t]*Version:[ \t]*)([^\r\n]*?)([ \t]*\r?)$")
MAIN = "BetterFriendlist.toc"
BRIDGE = "!BetterFriendlist_MenuBridge/!BetterFriendlist_MenuBridge.toc"
LOG = "CHANGELOG.md"


def git(repo, *args, data=None):
    command = ["git", "--no-optional-locks", "-C", str(repo), *args]
    result = subprocess.run(command, input=data, capture_output=True)
    if result.returncode:
        raise ValueError(result.stderr.decode(errors="replace").strip() or f"git {args[0]} failed")
    return result.stdout


def revision(repo, ref):
    return git(repo, "rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode().strip()


def version(value):
    match = STABLE.fullmatch(value)
    if not match:
        raise ValueError(f"Expected a stable version X.Y.Z, got {value!r}")
    return tuple(map(int, match[1].split(".")))


def formatted(numbers):
    return ".".join(map(str, numbers))


def choose_target(args, tags, published, report):
    """Keep the stable baseline independent from any reviewed beta ancestor."""
    series = {}
    for tag in tags:
        match = BETA.fullmatch(tag)
        if match and version(match[1]) > published:
            series.setdefault(version(match[1]), []).append((int(match[2]), tag))
    report["betaLines"] = [max(series[key])[1] for key in sorted(series)]
    explicit = BETA.fullmatch(args.version or "")
    if explicit:
        if args.kind not in ("Patch", "Beta"):
            raise ValueError(f"{args.kind} cannot target a beta version")
        args.kind = "Beta"
    major, minor, patch = published
    default = (major, minor + 1, 0) if args.kind in ("Minor", "Beta") else (major, minor, patch + 1)
    if args.kind in ("Beta", "Stable") and not args.version and series:
        if len(series) > 1:
            raise ValueError("Multiple beta lines exist. Choose the exact target with -Version.")
        default = next(iter(series))
    target = version(explicit[1] if explicit else args.version) if args.version else default
    number = formatted(target)
    previous = None
    if args.kind in ("Beta", "Stable"):
        candidates = sorted(series.get(target, []))
        if len(candidates) > 1 and candidates[-1][0] == candidates[-2][0]:
            raise ValueError("Ambiguous beta tags for the selected version")
        last, previous = candidates[-1] if candidates else (0, None)
        if args.kind == "Stable" and not previous:
            raise ValueError("Stable requires a beta line. Use Patch or Minor for a new stable line.")
        if args.kind == "Beta":
            if explicit and int(explicit[2]) != last + 1:
                raise ValueError(f"Expected {number}-beta{last + 1} after the last local tag")
            number += f"-beta{last + 1}"
    return target, number, previous


@contextmanager
def exclusive_start(repo):
    common = git(repo, "rev-parse", "--path-format=absolute", "--git-common-dir").decode().strip()
    lock = Path(common) / "bfl-development.lock"
    try:
        handle = lock.open("x")
    except FileExistsError:
        raise ValueError(f"Another start may be active. Check {lock} before retrying.") from None
    try:
        with handle:
            handle.write(f"pid={os.getpid()}\n")
        yield
    finally:
        lock.unlink()


def worktrees(repo):
    for record in git(repo, "worktree", "list", "--porcelain", "-z").decode().split("\0\0"):
        if record:
            fields = dict(line.partition(" ")[::2] for line in record.split("\0"))
            yield Path(fields["worktree"]).resolve(), fields


def metadata(repo, commit):
    """Read only tracked regular metadata, in one Git batch even on modular branches."""
    files = {}
    for entry in git(repo, "ls-tree", "-rz", commit).split(b"\0"):
        if not entry:
            continue
        info, raw_path = entry.split(b"\t", 1)
        path = os.fsdecode(raw_path)
        if path == LOG or TOC.fullmatch(path):
            mode, _, oid = info.split()
            if mode not in (b"100644", b"100755"):
                raise ValueError(f"Expected a regular file at {path}")
            files[path] = oid
    missing = {MAIN, BRIDGE, LOG} - files.keys()
    if missing:
        raise ValueError(f"Missing tracked metadata: {sorted(missing)}")
    blobs = git(repo, "cat-file", "--batch", data=b"\n".join(files.values()) + b"\n")
    for path in files:
        header, blobs = blobs.split(b"\n", 1)
        size = int(header.split()[2])
        files[path], blobs = blobs[:size], blobs[size + 1:]
    return files


def align(path, raw, published, target):
    text = raw.decode("utf-8-sig")
    if "\ufeff" in text:
        raise ValueError(f"{path}: unexpected embedded UTF-8 BOM")
    if path == LOG:
        headings = list(re.finditer(r"(?m)^##[ \t]+\[([^\]\r\n]+)\][^\r\n]*", text))
        names = [entry[1] for entry in headings]
        if names[:1] == ["DRAFT"]:
            names = names[1:]
        if not names or names[0] != published or "DRAFT" in names:
            raise ValueError(f"Expected one optional leading [DRAFT] and [{published}] in {LOG}")
        if headings[0][1] == "DRAFT":
            return raw
        start = headings[0].start()
        eol = "\r\n" if "\r\n" in text else "\n"
        text = text[:start] + "## [DRAFT]" + eol * 2 + text[start:]
    else:
        matches = list(VERSION_LINE.finditer(text))
        if len(matches) != 1 or matches[0][2] not in (published, target):
            raise ValueError(f"{path}: expected exactly one Version field at {published} or {target}")
        start, end = matches[0].span(2)
        text = text[:start] + target + text[end:]
    return text.encode("utf-8-sig" if raw.startswith(b"\xef\xbb\xbf") else "utf-8")


def replace_file(path, before, after):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        try:
            handle.write(after)
            handle.close()
            temp.chmod(path.stat().st_mode)
            if path.resolve() != path or path.read_bytes() != before:
                raise ValueError(f"File changed during initialization: {path}")
            os.replace(temp, path)
        finally:
            handle.close()
            temp.unlink(missing_ok=True)


def apply_changes(repo, changes):
    written = []
    try:
        for path, (old, new) in changes.items():
            replace_file(repo / path, old, new)
            written.append(path)
    except (OSError, ValueError) as error:
        failed = []
        for path in reversed(written):
            old, new = changes[path]
            try:
                replace_file(repo / path, new, old)
            except (OSError, ValueError):
                failed.append(path)
        if failed:
            raise ValueError(f"{error}. Check incomplete rollback for {failed}") from error
        raise


def inspect_target(path, branch_ref, commit, files, published, target):
    if (Path(git(path, "rev-parse", "--show-toplevel").decode().strip()).resolve() != path
            or revision(path, "HEAD") != commit):
        raise ValueError("Target checkout differs from the intended base")
    changes = {}
    for name, original in files.items():
        item = path / name
        if item.resolve() != item or not item.is_file():
            raise ValueError(f"Unsafe or missing metadata: {item}")
        raw = item.read_bytes()
        new = align(name, raw, published, target)
        expected = align(name, original, published, target)
        if new.replace(b"\r\n", b"\n") != expected.replace(b"\r\n", b"\n"):
            raise ValueError(f"Unexpected edits in {name}")
        if raw != new:
            changes[name] = (raw, new)

    # A second invocation may see our own complete, unstaged initialization.
    status = git(path, "status", "--porcelain=v1", "-z", "--untracked-files=normal")
    for entry in status.decode().split("\0"):
        if entry and (changes or entry[:3] != " M " or entry[3:] not in files):
            raise ValueError(f"Target has pending work: {entry}")
    git_dir = Path(git(path, "rev-parse", "--absolute-git-dir").decode().strip())
    pending = ["MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "rebase-merge", "rebase-apply", "sequencer"]
    if any((git_dir / name).exists() for name in pending):
        raise ValueError("A Git operation is in progress in the target checkout")
    if (git(path, "symbolic-ref", "HEAD").decode().strip() != branch_ref
            or revision(path, "HEAD") != commit):
        raise ValueError("Target branch or commit changed during preflight")
    return changes


def run(args, report):
    repo = args.repo.resolve()
    top = Path(git(repo, "rev-parse", "--show-toplevel").decode().strip()).resolve()
    if top != repo:
        raise ValueError(f"-Repo must be a checkout root: {top}")
    tags = git(repo, "tag", "--list").decode().splitlines()
    stable = [tag for tag in tags if STABLE.fullmatch(tag)]
    if not stable:
        raise ValueError("No stable local tag available. Verify the published release and fetch its tag.")
    tag = max(stable, key=version)
    latest = version(tag)
    published = version(args.published_version) if args.published_version else latest
    target, number, beta_tag = choose_target(args, tags, published, report)
    prefix = f"issue-{args.issue}-" if args.issue else ""
    branch = "codex/" + prefix + number
    root = args.worktree_root.resolve()
    path = root / (prefix + number.replace(".", "-")) / "BetterFriendlist"
    base = args.base_ref or "refs/tags/" + (beta_tag or tag)
    release = revision(repo, "refs/tags/" + tag)
    commit = revision(repo, base)
    conflicts = []
    if args.kind not in ("Beta", "Stable") and any(
            tag.removeprefix("v").startswith(number + "-beta") for tag in report["betaLines"]):
        conflicts.append(f"{number} already has a beta. Choose Beta to continue it or Stable to finalize it.")
    predecessor = formatted(published)
    if beta_tag:
        predecessor = beta_tag.removeprefix("v")
        beta_commit = revision(repo, "refs/tags/" + beta_tag)
        report.update(betaTag=beta_tag, betaCommit=beta_commit)
        if args.beta_commit and args.beta_commit.lower() != beta_commit:
            conflicts.append("Local beta tag does not match -BetaCommit")
        if (args.create or args.initialize) and not args.beta_commit:
            conflicts.append("Verify the published beta and supply its full -BetaCommit before writing")
        if git(repo, "merge-base", beta_commit, commit).decode().strip() != beta_commit:
            conflicts.append(f"Base {base} does not contain {beta_tag}")
    elif args.beta_commit:
        conflicts.append("No matching preceding beta for -BetaCommit")
    report.update(kind=args.kind, version=number, branch=branch, path=str(path), baseRef=base,
                  baseCommit=commit, latestLocalVersion=formatted(latest), releaseCommit=release,
                  publishedVersion=formatted(published) if args.published_version else None,
                  conflicts=conflicts)
    main = git(repo, "for-each-ref", "--format=%(objectname)", "refs/heads/main").decode().strip()
    if main and main != release and git(repo, "rev-list", "--count", main + ".." + release, "--").strip() == b"0":
        report["mainAheadCommit"] = main
    if len([item for item in stable if version(item) == latest]) > 1:
        conflicts.append("Ambiguous latest stable tag: check prefixed and unprefixed tag names")
    if latest != published:
        conflicts.append("Latest local stable tag differs from -PublishedVersion. Reconcile tags first.")
    if args.published_commit and args.published_commit.lower() != release:
        conflicts.append("Local stable tag does not match -PublishedCommit")
    # A symbolic base such as HEAD can resolve to the new target's own changed HEAD.
    if args.initialize and args.base_ref and args.base_ref.lower() != commit:
        conflicts.append("For -Initialize pass the reviewed full baseCommit as -BaseRef")
    if target <= latest or target <= published:
        conflicts.append("Development version must be newer than the latest stable release")
    if args.kind == "Hotfix" and commit != release:
        conflicts.append("Hotfix base must be the published release commit")
    elif git(repo, "merge-base", release, commit).decode().strip() != release:
        conflicts.append(f"Base {base} does not contain {tag}")
    if path.resolve() != path or "addons" in (part.lower() for part in path.parts):
        conflicts.append("Refusing a redirected or deployment path")

    trees = list(worktrees(repo))
    # Share ownership information with Context without scanning source clones a second time.
    hub = (args.root or Path.home() / "Documents/BFL").resolve()
    warnings = []
    records = load_handoffs(hub / "workflow" / "handoffs", [
        dict(path=str(directory), head=item.get("HEAD"),
             branch=item.get("branch", "").removeprefix("refs/heads/") or None)
        for directory, item in trees
    ], warnings)
    report["warnings"] = warnings
    report["handoffs"] = [row for row in records if row["status"] != "done"]
    if warnings and path.exists():
        conflicts.append("Review unreadable handoffs before reusing a target")
    for row in report["handoffs"]:
        if Path(row["repo"]) == path:
            conflicts.append(f"Review existing handoff {row['taskId']} at {path} before continuing")
    current = dict(trees).get(path)
    branch_ref = "refs/heads/" + branch
    exact = current is not None and current.get("branch") == branch_ref
    report["existing"] = exact
    suffix = number[len(formatted(target)):]
    marker = re.compile(r"(?<![0-9])" + r"[.-]".join(map(str, target)) + re.escape(suffix) + r"(?![0-9])")
    refs = git(repo, "for-each-ref", "--format=%(refname)", "refs/heads", "refs/remotes")
    for ref in refs.decode().splitlines():
        if marker.search(ref) and not (exact and ref == branch_ref):
            conflicts.append(f"Version already used by {ref}")
    report["existingWorktrees"] = []
    target_dirty = None
    for directory, fields in trees:
        active_ref = fields.get("branch", "")
        collision = (directory == path or marker.search(active_ref)
                     or marker.search(directory.parent.name + "/" + directory.name))
        toc_version = None
        if (directory / MAIN).is_file():
            contents = (directory / MAIN).read_bytes().decode("utf-8-sig", errors="replace")
            versions = [match[2] for match in VERSION_LINE.finditer(contents)]
            toc_version = versions[0] if len(versions) == 1 else None
            collision = collision or number in versions
        if collision:
            dirty = None
            if (directory / ".git").exists():
                dirty = bool(git(directory, "status", "--porcelain=v1", "-z", "--untracked-files=normal"))
            if directory == path:
                target_dirty = dirty
            report["existingWorktrees"].append({
                "path": str(directory), "branch": active_ref.removeprefix("refs/heads/") or None,
                "head": fields.get("HEAD"), "tocVersion": toc_version, "dirty": dirty,
            })
        if directory in path.parents:
            conflicts.append(f"Target would be inside checkout {directory}")
        if directory == path and exact:
            if directory == trees[0][0]:
                conflicts.append("Refusing to initialize the primary checkout")
            if "locked" in fields or "prunable" in fields:
                conflicts.append(f"Worktree is locked or stale at {directory}")
            if fields.get("HEAD") != commit:
                conflicts.append(f"Existing worktree HEAD differs from {base}. Review its changes first.")
        elif collision:
            conflicts.append(f"Worktree collision at {directory}")

    if exact and not conflicts and not (args.reuse or args.initialize):
        if target_dirty is False:
            conflicts.append("Clean checkout exists. Verify chat attachment and use -Create -Reuse if appropriate.")
        else:
            conflicts.append("Review existing work and coordinate ownership before continuing in this checkout.")
    if not exact and (path.exists() or path.parent.exists()):
        conflicts.append(f"Target folder already exists: {path.parent}")
    if args.initialize and (not exact or repo != path):
        conflicts.append("-Initialize requires -Repo pointing at the exact registered target")
    if (args.create or args.initialize) and not (args.published_version and args.published_commit):
        conflicts.append("Supply verified -PublishedVersion and full -PublishedCommit before writing")
    if conflicts:
        report["status"] = "blocked"
        return 1

    files = metadata(repo, commit)
    report["metadataFiles"] = list(files)
    for name, raw in files.items():
        align(name, raw, predecessor, number)
    if args.create and not exact:
        git(repo, "worktree", "add", "--no-track", "-b", branch, str(path), commit)
        if dict(worktrees(repo)).get(path, {}).get("branch") != branch_ref:
            raise ValueError(f"Unexpected checkout registration. Inspect {path}")
        report["status"] = "created"
    elif exact:
        changes = inspect_target(path, branch_ref, commit, files, predecessor, number)
        if args.initialize:
            apply_changes(path, changes)
            report.update(status="initialized" if changes else "unchanged", changedFiles=list(changes))
        else:
            report["status"] = "reused"
    else:
        report["status"] = "planned"
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--root", type=Path, help="Local coordination hub used by BFL-Context")
    parser.add_argument("--worktree-root", type=Path, required=True)
    parser.add_argument("--kind", type=str.title, choices=["Patch", "Minor", "Hotfix", "Beta", "Stable"], default="Patch")
    parser.add_argument("--beta-commit")
    parser.add_argument("--version")
    parser.add_argument("--issue", type=int)
    parser.add_argument("--base-ref")
    parser.add_argument("--published-version")
    parser.add_argument("--published-commit")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--create", action="store_true")
    modes.add_argument("--initialize", action="store_true")
    parser.add_argument("--reuse", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    report = {"changedFiles": []}
    try:
        if args.reuse and not args.create:
            raise ValueError("-Reuse requires -Create")
        if args.issue is not None and args.issue <= 0:
            raise ValueError("Issue number must be positive")
        check_git_environment()
        with exclusive_start(args.repo) if args.create or args.initialize else nullcontext():
            result = run(args, report)
    except (OSError, ValueError) as error:
        report.update(status="error", error=str(error))
        result = 1
    if args.json:
        print(json.dumps(report))
    else:
        for key, value in report.items():
            if value is not None and value != []:
                print(f"{key}: {value}")
    return result


if __name__ == "__main__":
    sys.exit(main())
