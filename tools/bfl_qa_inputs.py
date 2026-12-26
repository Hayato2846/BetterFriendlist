"""Describe Full QA inputs. Historical records never satisfy a check."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys

from bfl_context import check_git_environment
from bfl_qa import FocusedError, digest_file, digest_json, git
import bfl_smoke as smoke


def files(root, paths):
    for name in sorted(set(paths)):
        if not name or "__pycache__" in Path(name).parts:
            continue
        path = root / name
        if path.is_symlink():
            raise ValueError(f"Cannot identify linked QA input: {path}")
        yield name, digest_file(path) if path.is_file() else None


def snapshot(root, *, merge_base=None, outputs=()):
    # Include the index independently: staging a file can change what a check
    # sees without changing a single byte in the working tree.
    index = digest_json(git(root, "ls-files", "--stage", "-z"))
    exclude = [":(exclude,literal)" + path.relative_to(root).as_posix()
               for path in outputs if path.is_relative_to(root)]
    if merge_base:
        names = git(root, "ls-files", "--cached", "--others", "-z", "--", ".", *exclude)
        manifest = dict(files(root, names.split("\0")))
        changed = git(root, "diff", "--name-only", "--no-renames", "-z", "--")
        changed += git(root, "diff", "--cached", "--name-only", "--no-renames", "-z", "--")
        changed += git(root, "ls-files", "--others", "--exclude-standard", "-z", "--", ".", *exclude)
        committed = git(root, "diff", "--name-only", "--no-renames", "-z", merge_base, "HEAD", "--")
        changes = {name: manifest.get(name) for name in sorted(set((changed + committed).split("\0"))) if name}
        return dict(index=index, payload=digest_json(sorted(manifest.items())), changedFiles=changes, dirty=bool(changed))
    # A clean reference clone is described by HEAD and its index. Hash every
    # local override, deletion and extra file, including ignored source files.
    local = git(root, "ls-files", "--modified", "--others", "-z")
    return dict(index=index, localChanges=digest_json(list(files(root, local.split("\0")))))


def reference(root, name):
    path = smoke.checkout_path(root, name)
    if not (path / ".git").exists():
        return {"path": str(path), "missing": True}
    revision, _, subject = git(path, "log", "-1", "--no-notes", "--format=%H%n%s").strip().partition("\n")
    version = path / "version.txt"
    build = version.read_text(encoding="utf-8-sig").strip() if version.is_file() else subject
    return dict(path=str(path), revision=revision, version=build, **snapshot(path))


def inputs(repo, options):
    check_git_environment()

    def resolve(ref):
        return git(repo, "rev-parse", "--verify", "--end-of-options", ref + "^{commit}").strip()

    base = resolve(options.base_ref or "HEAD")
    merge = git(repo, "merge-base", "HEAD", base).strip()
    branch = git(repo, "symbolic-ref", "--short", "HEAD", optional=True)
    head = git(repo, "rev-parse", "HEAD").strip()
    root = options.reference_root.resolve() if options.reference_root else smoke.default_references(repo)
    manifest = (smoke.load_manifest(repo) if (repo / "tools/BFL-SmokeTests.json").is_file()
                else {"tests": [], "sources": {}})
    names = sorted(set().union(*(smoke.source_names(test, manifest["sources"]) for test in manifest["tests"])))
    lua = shutil.which(os.environ.get("BFL_LUA") or "lua")
    lua_version = None
    if lua:
        result = subprocess.run([lua, "-v"], capture_output=True, timeout=10, text=True, check=True)
        lua_version = (result.stdout + result.stderr).strip()
    versions = dict(powershell=options.powershell, git=git(repo, "--version").strip(),
                    python=platform.python_version(), lua=lua_version)
    with ThreadPoolExecutor(max_workers=4) as pool:
        refs = {name: pool.submit(reference, root, name) for name in names}
        checkout = snapshot(repo, merge_base=merge, outputs=[path.resolve() for path in options.output])
    return dict(branch=branch.strip() if branch else None, gitSha=head, baseCommit=base, mergeBase=merge,
                selectedTests=[test["file"] for test in manifest["tests"]], smokeMode="Full",
                referenceRoot=str(root), references={name: job.result() for name, job in refs.items()},
                performanceBaseCommit=resolve(options.performance_base) if options.performance_base else None,
                toolVersions=versions, lua=lua, python=sys.executable, scope=options.scope, **checkout)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-ref")
    parser.add_argument("--performance-base")
    parser.add_argument("--reference-root", type=Path)
    parser.add_argument("--powershell", required=True)
    parser.add_argument("--scope", required=True)
    parser.add_argument("--output", type=Path, action="append", default=[])
    try:
        state = inputs(Path.cwd().resolve(), parser.parse_args())
        print(json.dumps({"inputFingerprint": digest_json(state), "inputs": state}))
    except (OSError, ValueError, KeyError, FocusedError, smoke.SmokeError, subprocess.SubprocessError) as error:
        sys.exit(f"Could not identify QA inputs: {error}")
