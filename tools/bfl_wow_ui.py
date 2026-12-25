"""Only Update fetches or advances sources. RetryImpact records local comparisons."""
import argparse
import datetime as dt
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import time
from collections import defaultdict
from functools import cache

from bfl_wow_source import BRANCHES, SHA, UPSTREAM, addons_tree, checkout_path, commit_build, reference_root

GENERATED = "Blizzard_APIDocumentationGenerated"


class SourceError(Exception):
    pass


def execute(command, cwd, ok=(0,), timeout=90):
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_OPTIONAL_LOCKS="0", LC_ALL="C")
    try:
        p = subprocess.run(command, cwd=cwd, env=env, encoding="utf-8", errors="replace",
                           capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired as e:
        raise SourceError(f"{command[0]} timed out after {timeout}s") from e
    if p.returncode not in ok:
        raise SourceError((p.stderr or p.stdout).strip() or f"{command[0]} exited {p.returncode}")
    return p.stdout


def git(root, *args):
    return execute(["git", *args], root).strip()


def read_status(root, branch, max_age_hours, upstream=UPSTREAM):
    if not (root / ".git").exists() or Path(git(root, "rev-parse", "--show-toplevel")).resolve() != root:
        raise SourceError(f"Missing or invalid source checkout: {root}")
    status = git(root, "status", "--porcelain=v2", "--branch", "--untracked-files=normal").splitlines()
    metadata = dict(line[2:].split(" ", 1) for line in status if line.startswith("# "))
    remote_branch = BRANCHES[branch]
    actual = metadata.get("branch.head")
    if actual != remote_branch:
        raise SourceError(f"Expected {remote_branch}, found {actual or 'detached HEAD'}")
    origin = git(root, "remote", "get-url", "origin")
    if origin.removesuffix(".git") != upstream.removesuffix(".git"):
        raise SourceError(f"Unexpected origin URL: {origin}")
    head = metadata["branch.oid"]
    version = commit_build(git, root, head)
    addons = addons_tree(git, root, head)
    if not (root / addons).is_dir():
        raise SourceError(f"Missing checked-out AddOns tree: {root / addons}")
    dirty = any(not line.startswith("# ") for line in status)
    path = root / git(root, "rev-parse", "--git-path", "FETCH_HEAD")
    fetched, stamp, state = None, None, "missing"
    if path.exists():
        mtime = path.stat().st_mtime
        stamp = dt.datetime.fromtimestamp(mtime, dt.timezone.utc).isoformat(timespec="seconds")
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        # Ignore tags and unrelated branches, including not-for-merge entries.
        marker = f"\t\tbranch '{remote_branch}' of "
        matches = [line.split("\t")[0] for line in lines if marker in line
                   and line.partition(marker)[2].removesuffix(".git") == origin.removesuffix(".git")]
        state = "invalid" if lines else "empty"
        if len(matches) == 1 and SHA.fullmatch(matches[0]):
            fetched = matches[0]
            age = time.time() - mtime
            if fetched != head:
                state = "mismatch"
            elif age < -60:
                state = "future"
            elif age >= max_age_hours * 3600:
                state = "stale"
            else:
                state = "fresh"
    return dict(branch=branch, remote_branch=remote_branch, origin=origin, addons_path=addons,
                path=str(root), head=head, version=version, dirty=dirty,
                tracking=metadata.get("branch.upstream"), divergence=metadata.get("branch.ab"),
                fetch_head=fetched, fetched_at=stamp, freshness=state)


def impact_folder(root, branch):
    """Keep local retry state outside the source and addon checkouts."""
    parent = root.parent
    if parent.name == "bigwigs" and parent.parent.name == "references":
        folder = parent.parent.parent / "workflow" / "wow-ui-impact" / branch
    else:
        folder = parent / ".bfl-impact" / root.name / branch
    if os.name == "nt" and folder.is_absolute() and len(folder.drive) == 2:
        folder = Path("\\\\?\\" + str(folder))
    return folder


def queue_impact(root, branch, base, head):
    if not SHA.fullmatch(base) or not SHA.fullmatch(head) or base == head:
        raise SourceError("Expected two distinct full source commit hashes")
    folder = impact_folder(root, branch)
    folder.mkdir(parents=True, exist_ok=True)
    # The entire request is in the name. A crash cannot leave half-written JSON.
    marker = folder / f"{base}-{head}.pending"
    if not marker.with_suffix(".json").exists():
        try:
            marker.touch(exist_ok=False)
        except FileExistsError:
            pass


def pending_impacts(root, branch):
    folder = impact_folder(root, branch)
    try:
        names = os.listdir(folder)
    except FileNotFoundError:
        return []
    pending = []
    for name in sorted(names):
        if not name.endswith(".pending"):
            continue
        base, _, head = name.removesuffix(".pending").partition("-")
        if not SHA.fullmatch(base) or not SHA.fullmatch(head) or base == head:
            raise SourceError(f"Invalid pending comparison: {folder / name}")
        pending.append(dict(base=base, head=head))
    return pending


def complete_impact(root, branch, repo, published, comparison):
    """Persist the checked range and evidence before marking this one interval complete."""
    folder = impact_folder(root, branch)
    marker = folder / f"{comparison['base']}-{comparison['head']}.pending"
    receipt = dict(branch=branch, repo=str(repo), published_commit=published,
                   checkout_commit=git(repo, "rev-parse", "HEAD"),
                   completed_at=dt.datetime.now(dt.timezone.utc).isoformat(), impact=comparison)
    handle = tempfile.NamedTemporaryFile(dir=folder, mode="w", encoding="utf-8", delete=False)
    temp = Path(handle.name)
    try:
        with handle:
            json.dump(receipt, handle)
        os.replace(temp, marker.with_suffix(".json"))
        marker.unlink(missing_ok=True)
    finally:
        temp.unlink(missing_ok=True)


def update(root, before, max_age_hours, force, upstream=UPSTREAM):
    branch = before["branch"]
    remote_branch = BRANCHES[branch]
    if before["dirty"]:
        raise SourceError("Local changes present. Checkout preserved.")
    if git(root, "remote", "get-url", "origin").removesuffix(".git") != upstream.removesuffix(".git"):
        raise SourceError("Unexpected origin URL. Check the source configuration.")
    if before["tracking"] != f"origin/{remote_branch}":
        raise SourceError(f"Expected tracking branch origin/{remote_branch}")
    if not force and before["freshness"] == "fresh" and git(root, "rev-parse", "@{u}") == before["head"]:
        return dict(before, result="cached")
    # Keep FETCH_HEAD intact if the network is unavailable. Use the advertised
    # branch tip as independent evidence and refuse a racing upstream change.
    remote_ref = f"refs/heads/{remote_branch}"
    remote = git(root, "ls-remote", "--exit-code", "origin", remote_ref).split()
    if len(remote) != 2 or not SHA.fullmatch(remote[0]) or remote[1] != remote_ref:
        raise SourceError(f"Invalid upstream response for {remote_branch}")
    expected = remote[0]
    started = time.time()
    git(root, "fetch", "--atomic", "--no-tags", "--no-recurse-submodules", "origin",
        f"{remote_ref}:refs/remotes/origin/{remote_branch}")
    if git(root, "rev-parse", "@{u}") != expected or git(root, "rev-parse", "FETCH_HEAD") != expected:
        raise SourceError("Upstream changed or FETCH_HEAD does not match the advertised branch tip")
    version = commit_build(git, root, expected)
    addons = addons_tree(git, root, expected)
    if before["head"] != expected:
        if git(root, "merge-base", before["head"], expected) != before["head"]:
            raise SourceError("Local HEAD cannot fast-forward to the remote tip. Checkout preserved.")
        if (git(root, "branch", "--show-current") != remote_branch or git(root, "rev-parse", "HEAD") != before["head"]
                or git(root, "status", "--porcelain")):
            raise SourceError("Checkout changed during fetch. Fast-forward cancelled.")
        # Record before moving HEAD. Keep the range if the process or analysis fails.
        queue_impact(root, branch, before["head"], expected)
        git(root, "merge", "--ff-only", "--no-edit", expected)
    after = read_status(root, branch, max_age_hours, upstream)
    if (after["dirty"] or after["head"] != expected or after["fetch_head"] != expected
            or after["version"] != version or after["addons_path"] != addons or after["divergence"] != "+0 -0"
            or after["freshness"] != "fresh"
            or dt.datetime.fromisoformat(after["fetched_at"]).timestamp() < started - 1):
        raise SourceError("Could not verify clean HEAD, FETCH_HEAD and build after fetch")
    return dict(after, result="updated" if expected != before["head"] else "unchanged",
                previous_head=before["head"], previous_version=before["version"], upstream=expected)


# Read generated data as text. Never execute upstream Lua. Match the top-level
# entries in the generated Functions, Events and Tables arrays, not their fields.
NAME = re.compile(r'^\s*Name\s*=\s*"([^"]+)"', re.M)
KIND = re.compile(r'^\s*Type\s*=\s*"(Function|Event|Structure|Enumeration)"', re.M)
LITERAL = re.compile(r'^\s*LiteralName\s*=\s*"([^"]+)"', re.M)
NAMESPACE = re.compile(r'^\s*Namespace\s*=\s*"([^"]+)"', re.M)


def entries(text):
    namespace = NAMESPACE.search(text)
    # A generated file has one system declaration. The outer array itself
    # starts with a brace on a line of its own; its first child starts one level deeper.
    for block in re.finditer(r"(?ms)^([ \t]+)\{[ \t]*\n(?=[ \t]+Name\s*=)(.*?)^\1\},?[ \t]*$", text):
        body = block[2]
        name, kind = NAME.search(body), KIND.search(body)
        if not name or not kind:
            continue
        symbol = name[1]
        if kind[1] == "Event":
            literal = LITERAL.search(body)
            if literal:
                symbol = literal[1]
        elif kind[1] == "Function" and namespace:
            symbol = f"{namespace[1]}.{symbol}"
        contract = "\n".join(line.strip() for line in body.splitlines() if line.strip())
        yield symbol, dict(kind=kind[1], line=text.count("\n", 0, block.start(2)) + 1, contract=contract)


def lookup(root, symbol, addons):
    result = []
    needle = symbol.split(".")[-1]
    for folder in (GENERATED, "Blizzard_APIDocumentation"):
        for path in sorted((root / addons / folder).glob("*.lua")):
            data = path.read_text(encoding="utf-8-sig", errors="replace")
            if needle in data:
                for key, entry in entries(data):
                    if key == symbol or ("." not in symbol and key.endswith("." + symbol)):
                        result.append(dict(entry, symbol=key, file=path.relative_to(root).as_posix()))
    return result


def usages(root, symbol, limit, addons=None, forever=False):
    base = root / addons if addons else root
    globs = ["*.lua", "*.xml"]
    if not addons:
        globs += ["!**/{tools,Locales,Libs,libs,TestData,old_version,reference,predecessor,docs}/**"]
    else:
        globs += ["!Blizzard_APIDocumentation*/**"]
    args = ["rg", "--no-config", "--no-heading", "--no-ignore", "--color", "never", "-n", "-H",
            "-m", "2", "-e", rf"\b{re.escape(symbol)}\b"]
    for pattern in globs:
        args.extend(["-g", pattern])
    hits = execute(args + ["."], base, ok=(0, 1)).splitlines()
    definition = re.compile(rf'(?:\bname\s*=\s*["\x27]|\bfunction\s+){re.escape(symbol)}\b')

    def rank(line):
        comment = line.split(":", 2)[-1].lstrip().startswith(("--", "<!--"))
        declared = bool(definition.search(line))
        if not addons:
            return (comment, not declared, "Compat" not in line.split(":", 1)[0], line)
        other_game = ("Camelot" in line) != forever
        return (comment, not declared, "FriendsFrame" not in line, other_game, line)

    return [line[:280] for line in sorted(hits, key=rank)[:limit]]

SYMBOL = re.compile(r"\b(?:C_\w+\.\w+|[A-Za-z_]\w{3,})\b")
SOCIAL = re.compile(r"BattleNet|FriendList|Social|Guild|PartyInfo|Club|ChatInfo|QuickJoin|RecentAllies", re.I)
SECURITY = re.compile(r"Secret|Restricted|Protected|Taint|Lockdown", re.I)


def inventory(repo, published_commit=None):
    """Include the checkout's edits and, optionally, a verified release without switching branches."""
    if published_commit:
        if not SHA.fullmatch(published_commit):
            raise SourceError("Expected the full published commit SHA")
        if git(repo, "cat-file", "-t", published_commit) != "commit":
            raise SourceError("Resolve the published tag to a commit before comparing")
    if not (repo / "BetterFriendlist.toc").is_file():
        raise SourceError(f"BetterFriendlist.toc missing in {repo}")
    files = git(repo, "ls-files", "-co", "--exclude-standard", "--", "*.lua", "*.xml").splitlines()
    index = defaultdict(set)
    def collect(name, content, scope):
        if name.split("/")[0] in {"tools", "Libs", "Locales", "TestData", "old_version", "reference",
                                  "predecessor", "docs", "BetterFriendlist_DevTools"}:
            return
        for key in set(SYMBOL.findall(re.sub(r"--[^\n]*", "", content))):
            index[key].add(scope + name)

    for name in files:
        path = repo / name
        if path.is_file() and not path.is_symlink():
            collect(name, path.read_text(encoding="utf-8-sig", errors="replace"),
                    "checkout:" if published_commit else "")
    if published_commit:
        # Inspect tracked blobs in memory. Do not extract files into either checkout.
        try:
            # Git archive rejects a glob that matches no file in this particular release.
            paths = git(repo, "ls-tree", "-r", "--name-only", "-z", published_commit).split("\0")
            patterns = ["*" + suffix for suffix in (".lua", ".xml") if any(p.endswith(suffix) for p in paths)]
            data = subprocess.run(["git", "archive", "--format=tar", published_commit, "--",
                                   "BetterFriendlist.toc", *patterns], cwd=repo, timeout=60,
                                  check=True, capture_output=True).stdout
            with tarfile.open(fileobj=io.BytesIO(data), mode="r:") as archive:
                if "BetterFriendlist.toc" not in archive.getnames():
                    raise SourceError("Published commit has no BetterFriendlist.toc")
                for member in archive:
                    if member.isfile() and member.name.endswith((".lua", ".xml")):
                        content = archive.extractfile(member).read().decode("utf-8-sig", errors="replace")
                        collect(member.name, content, "release:")
        except (tarfile.TarError, subprocess.SubprocessError) as exc:
            raise SourceError(f"Unable to read BetterFriendlist release {published_commit}: {exc}") from exc
    return index


def impact(root, base, head, index):
    if not re.fullmatch(r"[a-fA-F0-9]{7,40}", base):
        raise SourceError("Use a source commit hash (7-40 hex digits) for -From")
    old = git(root, "rev-parse", "--verify", base + "^{commit}")
    old_tree = f"{old}:{addons_tree(git, root, old)}"
    addons = addons_tree(git, root, head)
    new_tree = f"{head}:{addons}"
    files = git(root, "diff", "--no-renames", "--name-only", old_tree, new_tree).splitlines()
    findings = []
    docs = f"{GENERATED}/"
    # Compare symbols across the entire delta. A move to another documentation
    # file with the same contract is not a removal and re-addition.
    def changed_entries(tree):
        changed = {}
        tree_id = git(root, "rev-parse", tree)
        existing = set(git(root, "ls-tree", "-r", "--name-only", tree_id, "--", docs).splitlines())
        for path in sorted(existing.intersection(files)):
            if path.endswith(".lua"):
                for key, entry in entries(git(root, "show", f"{tree_id}:{path}")):
                    changed[key] = dict(entry, file=path)
        return changed

    a, b = changed_entries(old_tree), changed_entries(new_tree)
    for key in sorted(a.keys() | b.keys()):
        left, right = (m.get(key, {}).get("contract", "") for m in (a, b))
        if left == right:
            continue
        entry = b.get(key) or a[key]
        path = entry["file"]
        used = set(index.get(key, ()))
        # Restrict field inference to social data. Fields such as "name" or
        # "icon" alone match many unrelated UI modules.
        if entry["kind"] == "Structure" and SOCIAL.search(path):
            fields = [{line for line in text.splitlines() if line.startswith("{ Name")} for text in (left, right)]
            for line in fields[0] ^ fields[1]:
                match = re.search(r'Name = "(\w{6,})"', line)
                if match:
                    used.update(index.get(match[1], ()))
        if not used and not SOCIAL.search(path):
            continue
        change = "removed" if not right else "added" if not left else "changed"
        changed = set(left.splitlines()) ^ set(right.splitlines())
        restricted = any(SECURITY.search(line) for line in changed)
        findings.append(dict(change=change, symbol=key, file=f"{addons}/{path}", review_restrictions=restricted,
                             bfl=sorted(used), lines=sorted(changed)))
    findings.sort(key=lambda hit: (not hit["bfl"], hit["change"] != "removed",
                                   not hit["review_restrictions"], hit["change"] == "added"))
    # Native edits may affect behavior even without any signature change.
    patch = git(root, "diff", "--no-renames", "--no-ext-diff", "--ignore-cr-at-eol", "-U0", old_tree,
                new_tree, "--", "*.lua", "*.xml", "*.toc", f":(exclude){docs}*")
    native = defaultdict(set)
    path = None
    for line in patch.splitlines():
        if line.startswith("diff --git a/"):
            path = line.partition(" b/")[2]
        elif path and line.startswith(("+", "-")) and not line.startswith(("+++", "---")):
            # A global such as C_Timer appearing in another addon's diff is
            # weak evidence. Keep definitions and social call sites.
            for name in re.findall(r'(?:\bname="|\bfunction\s+)(\w+)', line):
                if name in index and (name.endswith(("Template", "Mixin")) or name.startswith("Friends")):
                    native[path].add(name)
            if SOCIAL.search(path) or "FriendsFrame" in path:
                for name in SYMBOL.findall(line):
                    if name in index and (name.startswith("C_") or re.fullmatch(r"[A-Z]{2,}_[A-Z_0-9]*", name)):
                        native[path].add(name)
            if "FriendsFrame" in path or "FriendsListUtil" in path:
                native[path].add("FriendsFrame")
    for path, names in sorted(native.items()):
        owners = set().union(*(index.get(name, set()) for name in names))
        findings.append(dict(change="native", symbol=", ".join(sorted(names)), file=f"{addons}/{path}",
                             bfl=sorted(owners)))
    return dict(base=old, head=head, files_changed=len(files), findings=findings)


def retry_impacts(root, row, repo, published, get_inventory, previous):
    """Replay exact historical deltas, even if a newer fast-forward has since occurred."""
    branch = row["branch"]
    if previous:
        if git(root, "merge-base", previous, row["head"]) != previous:
            raise SourceError("The requested baseline is not an ancestor of the source HEAD")
        queue_impact(root, branch, previous, row["head"])
    row["comparisons"] = []
    errors = []
    for job in pending_impacts(root, branch):
        base, head = job["base"], job["head"]
        try:
            if (git(root, "merge-base", head, row["head"]) != head
                    or git(root, "merge-base", base, head) != base):
                raise SourceError("Pending comparison is outside the checked-out source history")
            comparison = impact(root, base, head, get_inventory())
            comparison.update(previous_version=commit_build(git, root, base), version=commit_build(git, root, head))
            complete_impact(root, branch, repo, published, comparison)
            row["comparisons"].append(comparison)
        except (SourceError, OSError, ValueError) as exc:
            errors.append(f"{base}..{head}: {exc}")
    if errors:
        raise SourceError("; ".join(errors))


def render(result, limit):
    for row in result["sources"]:
        print(f"{row['branch']:21} {row.get('version', '-'):16} {row.get('head', '-')[:12]} "
              f"{row.get('result', '')} {row.get('freshness', '')} {row.get('fetched_at') or '-'}"
              f"{' DIRTY' if row.get('dirty') else ''}")
        if "error" in row:
            print(f"  ERROR {row['path']}: {row['error']}")
        if "contracts" in row and not row["contracts"]:
            print("  No matching documentation entry. Check usage and client availability.")
        for hit in row.get("usage", []):
            print("  " + hit)
        for job in row.get("pending_impacts", []):
            print(f"  Pending: {job['base']}..{job['head']}")
        for changes in ([row["impact"]] if "impact" in row else row.get("comparisons", [])):
            print(f"  {changes['base']}..{changes['head']}")
            print(f"  {changes['files_changed']} changed addon files, {len(changes['findings'])} static candidates")
            for finding in changes["findings"][:limit]:
                flags = " [restrictions]" if finding.get("review_restrictions") else ""
                owners = ", ".join(finding["bfl"][:2]) or "check social UI"
                print(f"  {finding['change']} {finding['symbol']}{flags} -> {owners}")
            if len(changes["findings"]) > limit:
                print("  Use -Json for all findings.")
    for group in result.get("groups", []):
        print(f"\n{group['symbol']} ({', '.join(group['sources'])})\n{group['contract']}")
    if "bfl_usage" in result:
        print(f"\nBetterFriendlist ({result['repo']}):")
        print("\n".join(result["bfl_usage"]) or "No direct references found.")
    print(f"\n{len(result['sources'])} checked, {result['failed']} failed, "
          f"{sum(row.get('freshness') != 'fresh' for row in result['sources'])} without fresh fetch evidence.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", type=str.lower,
                        choices=("status", "api", "usage", "compare", "impact", "retryimpact", "update"))
    parser.add_argument("--branch", action="append", choices=BRANCHES)
    parser.add_argument("--root", action="append", default=[], metavar="BRANCH=PATH")
    parser.add_argument("--references", type=Path)
    parser.add_argument("--repo", type=Path)
    parser.add_argument("--published-commit")
    parser.add_argument("--symbol")
    parser.add_argument("--from", dest="base")
    parser.add_argument("--max-age-hours", type=int, default=72)
    parser.add_argument("--force-refresh", action="store_true")
    parser.add_argument("--limit", type=int, default=5)
    parser.add_argument("--json", action="store_true")
    options = parser.parse_args()
    action = options.action
    if action != "update":
        os.environ["GIT_NO_LAZY_FETCH"] = "1"
    if options.published_commit and (action not in ("impact", "retryimpact") or not SHA.fullmatch(options.published_commit)):
        parser.error("Use -PublishedCommit with Impact or RetryImpact and a full BetterFriendlist commit SHA")
    if action == "retryimpact":
        if not options.published_commit or not options.repo:
            parser.error("RetryImpact requires -Repo and a verified -PublishedCommit")
        if options.base and (len(options.branch or []) != 1 or not SHA.fullmatch(options.base)):
            parser.error("Backfill needs one -Branch and the previous full source SHA in -From")
    if options.max_age_hours < 1:
        parser.error("Use --force-refresh for an unconditional update")
    if action in ("api", "usage", "compare") and not re.fullmatch(r"\w+(?:\.\w+)?", options.symbol or ""):
        parser.error("Provide a symbol such as C_FriendList.GetFriendInfoByIndex or FRIENDLIST_UPDATE")
    if action == "impact" and (not options.base or len(options.branch or []) != 1):
        parser.error("Impact needs one -Branch and the previous source SHA in -From")
    overrides = {}
    for arg in options.root:
        key, sep, path = arg.partition("=")
        if not sep or key not in BRANCHES or not path:
            parser.error("Expecting --root BRANCH=PATH")
        overrides[key] = path
    repo = (options.repo or Path.cwd()).resolve()
    parent = options.references or reference_root(repo)
    if options.references and (parent / "bigwigs").is_dir():
        parent = parent / "bigwigs"
    selected = options.branch or (["live"] if action in ("api", "usage") else BRANCHES)
    result = dict(action=action, repo=str(repo), sources=[], failed=0)
    if options.published_commit:
        result["published_commit"] = options.published_commit
    groups = defaultdict(list)

    @cache
    def get_inventory():
        return inventory(repo, options.published_commit)

    for branch in dict.fromkeys(selected):
        env_flavor = branch.upper().replace("-", "_")
        override = overrides.get(branch) or (not options.references and os.getenv(f"WOW_UI_{env_flavor}_ROOT"))
        root = Path(override or checkout_path(parent, branch)).resolve()
        row = dict(branch=branch, path=str(root))
        try:
            row = read_status(root, branch, options.max_age_hours)
            if action in ("status", "retryimpact") and (
                    row["dirty"] or row["freshness"] not in ("fresh", "stale")
                    or row["tracking"] != f"origin/{BRANCHES[branch]}" or row["divergence"] != "+0 -0"):
                raise SourceError("Check local edits, tracking branch, divergence and FETCH_HEAD evidence")
            if action == "update":
                row = update(root, row, options.max_age_hours, options.force_refresh)
            if action == "retryimpact":
                retry_impacts(root, row, repo, options.published_commit, get_inventory, options.base)
            if action in ("api", "compare"):
                row["contracts"] = lookup(root, options.symbol, row["addons_path"])
                for entry in row["contracts"]:
                    groups[(entry["symbol"], entry["contract"])].append(f"{branch} {entry['file']}:{entry['line']}")
            if action in ("api", "usage", "compare"):
                row["usage"] = usages(root, options.symbol, options.limit, row["addons_path"],
                                      forever=branch in ("forever", "forever-ptr"))
            if action == "impact" or row.get("result") == "updated":
                base = options.base if action == "impact" else row["previous_head"]
                row["impact"] = impact(root, base, row["head"], get_inventory())
        except (SourceError, OSError, ValueError) as exc:
            if action == "update":
                try:
                    row.update(read_status(root, branch, options.max_age_hours))
                except (SourceError, OSError, ValueError):
                    pass
            row["error"] = str(exc)
            result["failed"] += 1
        if action in ("status", "update", "retryimpact"):
            try:
                row["pending_impacts"] = pending_impacts(root, branch)
            except (SourceError, OSError) as exc:
                if "error" not in row:
                    result["failed"] += 1
                row["error"] = (row.get("error", "") + " " + str(exc)).strip()
        result["sources"].append(row)
    if action in ("api", "usage", "compare"):
        result["groups"] = [dict(symbol=name, contract=text, sources=locations)
                            for (name, text), locations in groups.items()]
        try:
            result["bfl_usage"] = usages(repo, options.symbol, options.limit)
        except (SourceError, OSError) as exc:
            result["failed"] += 1
            result["bfl_usage"] = [f"ERROR {exc}"]
    if options.json:
        print(json.dumps(result, ensure_ascii=True))
    else:
        render(result, options.limit)
    return int(bool(result["failed"]))


if __name__ == "__main__":
    sys.exit(main())
