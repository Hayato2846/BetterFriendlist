"""Select supplemental local Lua smoke tests and reuse only exact successful runs."""

import argparse
from contextlib import redirect_stdout
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import shutil
import stat
import subprocess
import sys
import tempfile
from types import SimpleNamespace

import bfl_start
from bfl_context import check_git_environment


class FocusedError(Exception):
    pass


def git(repo, *args, optional=False):
    result = subprocess.run(
        ["git", "--no-optional-locks", "-C", str(repo), *args],
        capture_output=True, timeout=60, check=False,
    )
    if result.returncode:
        if optional:
            return None
        message = result.stderr.decode("utf-8", errors="replace").strip()
        raise FocusedError(f"Git failed for {repo}: {message}")
    return result.stdout.decode("utf-8")


def changed_files(repo, base_ref):
    base = git(repo, "rev-parse", "--verify", "--end-of-options", base_ref + "^{commit}", optional=True)
    merge_base = git(repo, "merge-base", "HEAD", base.strip(), optional=True) if base else None
    queries = [
        ("diff", "--name-only", "--no-renames", "-z", "--cached", "--"),
        ("diff", "--name-only", "--no-renames", "-z", "--"),
        ("ls-files", "-z", "--others", "--exclude-standard"),
    ]
    if merge_base:
        queries.append(("diff", "--name-only", "--no-renames", "-z", merge_base.strip(), "HEAD", "--"))
    paths = [path for query in queries for path in git(repo, *query).split("\0") if path]
    return paths, merge_base.strip() if merge_base else None


def version_only_tocs(repo, paths, base):
    """Narrow only a coordinated bump. Conflicting index/worktree edits stay full."""
    touched = [path for path in paths if bfl_start.TOC.fullmatch(path)]
    if not base or not touched or len(set(touched)) != len(touched):
        return set()
    try:
        original = bfl_start.metadata(repo, base)
        original.pop(bfl_start.LOG)
        if original.keys() != set(touched) or git(repo, "diff", "--summary", base, "--", *touched):
            return set()
        versions = set()
        for path, before in original.items():
            current = repo / path
            if current.resolve() != current or not current.is_file():
                return set()
            after = current.read_bytes()
            old = bfl_start.VERSION_LINE.search(before.decode("utf-8-sig"))
            new = bfl_start.VERSION_LINE.search(after.decode("utf-8-sig"))
            if not old or not new or old[2].startswith("v") or new[2].startswith("v"):
                return set()
            if bfl_start.version(old[2]) >= bfl_start.version(new[2]):
                return set()
            expected = bfl_start.align(path, before, old[2], new[2])
            if expected.replace(b"\r\n", b"\n") != after.replace(b"\r\n", b"\n"):
                return set()
            versions.add((old[2], new[2]))
        return set(touched) if len(versions) == 1 else set()
    except (ValueError, OSError, FocusedError, subprocess.SubprocessError):
        return set()


def select_tests(repo, tests, paths, base):
    """Only direct fixture inputs narrow scope. Shared or unmapped paths use Full."""
    inventory = {test["file"]: (repo / "tools" / test["file"]).read_text(encoding="utf-8-sig")
                 for test in tests}
    matched, unknown = {}, []
    manifests = version_only_tocs(repo, paths, base)
    toc_tests = [name for name, script in inventory.items() if re.search(r"\.toc\b", script, re.I)]
    for path in sorted(set(paths)):
        if path in manifests and toc_tests:
            matched[path] = toc_tests
            continue
        if path in {"README.md", "AGENTS.md"} or (
            path.startswith(("docs/", ".agents/")) and path.lower().endswith(".md")
        ):
            continue
        if path.startswith("tools/") and path.removeprefix("tools/") in inventory:
            if (repo / path).is_file():
                matched[path] = [path.removeprefix("tools/")]
                continue
        if path == "CHANGELOG.md" or re.fullmatch(r"(?:Modules|Utils|UI|Data)/.+\.(?:lua|xml)", path):
            # Smoke scripts conventionally name repository-relative files in fixtures.
            literal = re.compile(r"(?<![\w./])/?" + re.escape(path) + r"(?![\w./])")
            consumers = [name for name, script in inventory.items() if literal.search(script)]
            if consumers:
                matched[path] = consumers
                continue
        unknown.append(path)
    if not base or unknown:
        return "full", list(inventory), matched, unknown
    requested = {name for consumers in matched.values() for name in consumers}
    return "focused" if requested else "none", [name for name in inventory if name in requested], matched, unknown


def digest_file(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def digest_json(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=True).encode()).hexdigest()


def is_link(entry):
    attributes = entry.stat(follow_symlinks=False)
    return entry.is_symlink() or bool(
        getattr(attributes, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    )


def fingerprint_tree(root):
    """Hash actual contents, including ignored and untracked input files."""
    if not root.is_dir():
        raise FocusedError(f"Input directory missing: {root}")
    manifest = []
    pending = [root]
    while pending:
        folder = pending.pop()
        with os.scandir(folder) as listing:
            for entry in listing:
                if entry.name in {".git", "__pycache__"}:
                    continue
                if is_link(entry):
                    raise FocusedError(f"Cannot cache inputs containing a link: {entry.path}")
                path = Path(entry.path)
                if entry.is_dir(follow_symlinks=False):
                    pending.append(path)
                elif entry.is_file(follow_symlinks=False):
                    manifest.append((path.relative_to(root).as_posix(), digest_file(path)))
                else:
                    raise FocusedError(f"Cannot cache non-regular input: {entry.path}")
    return digest_json(sorted(manifest))


def source_inputs(reference_root, names, use_whole_root):
    if not names:
        return {}
    if use_whole_root:
        return {"references": fingerprint_tree(reference_root)}
    return {name: fingerprint_tree(reference_root / f"wow-ui-source-{name}") for name in sorted(names)}


def supports_lua_fingerprint(lua):
    # Ubuntu installs lua5.4 as the binary itself. Its ".4" is part of the version.
    return lua.suffix.lower() in {"", ".exe"} or (isinstance(lua, PurePosixPath) and lua.name == "lua5.4")


def exact_state(repo, reference_root, names, use_whole_root, report, options):
    interpreter = shutil.which(options.lua)
    git_executable = shutil.which("git")
    if not interpreter or not git_executable:
        raise FocusedError("Lua and Git must be available to fingerprint the toolchain")
    if any(key.startswith(("LUA_INIT", "LUA_PATH", "LUA_CPATH", "PYTHONPATH", "PYTHONHOME")) and value
           for key, value in os.environ.items()):
        raise FocusedError("Interpreter search paths or startup scripts are customized")
    lua = Path(interpreter).resolve()
    if not supports_lua_fingerprint(lua):
        raise FocusedError(f"Cannot fingerprint Lua launcher: {lua}")
    branch = git(repo, "symbolic-ref", "--short", "HEAD", optional=True)
    references = {
        name: git(reference_root / f"wow-ui-source-{name}", "rev-parse", "HEAD").strip()
        for name in sorted(names)
    }
    return {
        "branch": branch.strip() if branch else None,
        "gitSha": git(repo, "rev-parse", "HEAD").strip(),
        "payload": fingerprint_tree(repo),
        "referenceRoot": str(reference_root) if reference_root else None,
        "references": source_inputs(reference_root, names, use_whole_root),
        "referenceRevisions": references,
        "scope": report,
        "timeout": options.timeout,
        "lua": [str(lua), digest_file(lua)],
        "luaLibraries": {path.name: digest_file(path) for path in lua.parent.glob("*.dll")},
        "git": [git_executable, digest_file(Path(git_executable))],
        "python": [sys.executable, sys.version, digest_file(Path(sys.executable))],
        "selector": {
            name: digest_file(Path(__file__).with_name(name))
            for name in ("bfl_qa.py", "bfl_start.py", "bfl_context.py", "BFL-FocusedTests.ps1")
        },
        "environmentHash": digest_json(dict(os.environ)),
    }


def read_cached(path, expected):
    try:
        record = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    if not isinstance(record, dict):
        return None
    if all(record.get(key) == value for key, value in expected.items()) and isinstance(record.get("timestampUtc"), str):
        return record
    return None


def store_cached(path, record):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary_path = None
    try:
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as handle:
            temporary_path = Path(handle.name)
            json.dump(record, handle, indent=2)
            handle.write("\n")
        os.replace(temporary_path, path)
    finally:
        if temporary_path:
            temporary_path.unlink(missing_ok=True)


def run(options):
    check_git_environment()
    repo = options.repo.resolve()
    if Path(git(repo, "rev-parse", "--show-toplevel").strip()).resolve() != repo:
        raise FocusedError(f"Use the BetterFriendlist checkout root for -Repo: {repo}")
    smoke_script = repo / "tools/bfl_smoke.py"
    if not smoke_script.is_file():
        raise FocusedError(f"Smoke runner is missing: {smoke_script}")
    # The installed fallback must use this checkout's smoke runner and source mapping.
    sys.path.insert(0, str(smoke_script.parent))
    try:
        smoke = SimpleNamespace(**runpy.run_path(str(smoke_script)))
    finally:
        sys.path.pop(0)
    try:
        return run_selected(repo, options, smoke)
    except smoke.SmokeError as error:
        raise FocusedError(str(error)) from error


def run_selected(repo, options, smoke):
    manifest = smoke.load_manifest(repo)
    paths, base = changed_files(repo, options.base_ref)
    scope, selected, matched, unknown = select_tests(repo, manifest["tests"], paths, base)
    report = {
        "repository": str(repo), "baseRef": options.base_ref, "mergeBase": base,
        "scope": scope, "changedFiles": sorted(set(paths)), "tests": selected, "matched": matched, "unmapped": unknown,
    }
    if options.list or not selected:
        return 0, dict(report, status="listed" if options.list else "no-tests")

    tests = [test for test in manifest["tests"] if test["file"] in selected]
    sources = set().union(*(smoke.source_names(test, manifest["sources"]) for test in tests))
    use_whole_root = any("{references}" in test["arguments"] for test in tests)
    reference_root = options.reference_root.resolve() if options.reference_root else None
    if sources and reference_root is None:
        reference_root = smoke.default_references(repo)
    state = None
    if scope == "focused":
        try:
            state = exact_state(repo, reference_root, sources, use_whole_root, report, options)
        except (FocusedError, OSError, subprocess.SubprocessError) as error:
            report["cacheNote"] = str(error)
    if state:
        fingerprint = digest_json(state)
        cache = options.root.resolve() / "workflow" / "focused-tests" / f"{fingerprint}.json"
        receipt = {
            "schemaVersion": 1, "repository": str(repo), "branch": state["branch"],
            "gitSha": state["gitSha"], "timestampUtc": None, "fingerprint": fingerprint,
            "tests": selected, "status": "passed",
        }
        expected = {key: value for key, value in receipt.items() if key != "timestampUtc"}
        previous = None if options.no_reuse else read_cached(cache, expected)
        if previous:
            return 0, dict(report, status="reused", receipt=previous)
        # A forced recheck supersedes the earlier success even if interrupted or failed.
        if options.no_reuse:
            cache.unlink(missing_ok=True)

    smoke_options = SimpleNamespace(
        repo=repo, mode="Full", lua=options.lua, timeout=options.timeout,
        reference_root=reference_root, report=None, test=selected, list=False,
    )
    with redirect_stdout(sys.stderr if options.json else sys.stdout):
        code = smoke.run_tests(smoke_options, manifest)
    if code == 0 and state:
        try:
            post = exact_state(repo, reference_root, sources, use_whole_root, report, options)
            if state == post:
                receipt["timestampUtc"] = datetime.now(timezone.utc).isoformat()
                store_cached(cache, receipt)
                report["receipt"] = receipt
            else:
                report["cacheNote"] = "Inputs changed while smoke tests were running."
        except (FocusedError, OSError, subprocess.SubprocessError) as error:
            report["cacheNote"] = str(error)
    return code, dict(report, status="passed" if code == 0 else "failed")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parent.parent)
    parser.add_argument("--root", type=Path, default=Path.home() / "Documents/BFL")
    parser.add_argument("--base-ref", default="main")
    parser.add_argument("--reference-root", type=Path)
    parser.add_argument("--lua", default=os.environ.get("BFL_LUA", "lua"))
    parser.add_argument("--timeout", type=int, default=60)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--no-reuse", action="store_true")
    options = parser.parse_args(argv)
    try:
        code, report = run(options)
    except (FocusedError, OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        code, report = 2, {"status": "error", "error": str(error)}
    if options.json:
        print(json.dumps(report, indent=2))
    elif "error" in report:
        print(f"[FAIL] {report['error']}", file=sys.stderr)
    else:
        print(f"[BFL] {report['scope']}: {report['status']} ({len(report['tests'])} tests)")
        if report["unmapped"]:
            print("Unmapped changes requiring the full smoke inventory: " + ", ".join(report["unmapped"]))
        if not report["mergeBase"]:
            print(f"No merge base for {report['baseRef']}. Using the full smoke inventory.")
        if options.list or report["status"] == "reused":
            for test in report["tests"]:
                print(test)
        if report.get("cacheNote"):
            print(f"[INFO] Focused results were not cached: {report['cacheNote']}")
    return code


if __name__ == "__main__":
    sys.exit(main())
