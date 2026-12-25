"""Source identities and snapshot metadata shared by WoW UI and smoke tooling."""

from pathlib import Path
import re


UPSTREAM = "https://github.com/BigWigsMods/WoWUI.git"
BRANCHES = {
    "live": "live", "ptr": "ptr", "ptr2": "ptr2", "forever": "forever",
    "forever-ptr": "forever-ptr", "classic_anniversary": "tbc", "classic_ptr": "mists-ptr",
    "classic_era": "vanilla", "classic": "mists",
}
ADDONS_PATHS = ("AddOns", "Interface/AddOns")
BUILD = re.compile(r"\d+\.\d+\.\d+\.\d+")
SHA = re.compile(r"[a-f0-9]{40}")


def reference_root(repo):
    for parent in repo.parents:
        candidate = parent / "references" / "bigwigs"
        if candidate.parent.is_dir():
            return candidate
    return Path.home() / "Documents/BFL/references/bigwigs"


def checkout_path(root, flavor):
    return root / f"wow-ui-source-{flavor}"


def commit_build(git, root, revision):
    subject = git(root, "log", "-1", "--no-notes", "--no-decorate", "--format=%s", revision, "--")
    if not BUILD.fullmatch(subject):
        raise ValueError(f"Expected a BigWigsMods build number in the commit subject, got {subject!r}")
    return subject


def addons_tree(git, root, revision):
    files = git(root, "ls-tree", revision, "--", *ADDONS_PATHS).splitlines()
    paths = [line.partition("\t")[2] for line in files if line.startswith("040000 tree ")]
    if len(paths) != 1 or paths[0] not in ADDONS_PATHS:
        raise ValueError(f"Expected exactly one Blizzard AddOns tree at {revision}, found {paths}")
    return paths[0]
