"""Temporary local Git repositories only. No connector or network required."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import bfl_start as start


COMPANION = "BetterFriendlist_Settings/BetterFriendlist_Settings.toc"
QA = "tools/BFL-QA.toc"
THIRD_PARTY = "Libs/BetterFriendlist_Test/BetterFriendlist_Test.toc"
TOC = b"\xef\xbb\xbf## Version: 3.2.10  \r\n## Title: BFL\r\n"
LOG = b"\xef\xbb\xbf# Changelog\n\n## [3.2.10] - 2026-01-01\n\nExisting text.\n"


class StartTests(unittest.TestCase):
    def setUp(self):
        # A caller's Git overrides must never redirect fixture writes.
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
            self.assertFalse(os.getenv(key), f"Clear {key} before running isolated Git tests")
        temp = tempfile.TemporaryDirectory(prefix="BFL start ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.repo = self.root / "source repo"
        self.repo.mkdir()
        self.trees = self.root / "worktrees"
        self.git("init", "--initial-branch=main")
        self.git("config", "user.name", "Local Test")
        self.git("config", "user.email", "test@example.invalid")
        self.git("config", "core.autocrlf", "false")
        self.git("config", "core.hooksPath", str(self.root / "no-hooks"))
        self.git("config", "commit.gpgSign", "false")
        for filename in (start.MAIN, start.BRIDGE, COMPANION, QA, THIRD_PARTY):
            path = self.repo / filename
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_bytes(TOC)
        (self.repo / start.LOG).write_bytes(LOG)
        self.git("add", ".")
        self.git("commit", "-m", "fixture")
        for tag in ("v3.2.9", "v3.2.10", "v3.4.0-alpha", "backup"):
            self.git("update-ref", "refs/tags/" + tag, "HEAD")

    def git(self, *args, repo=None):
        return start.git(repo or self.repo, *args).decode().strip()

    def invoke(self, *args, repo=None, published=True, with_commit=True, fail=False):
        command = [sys.executable, "-X", "utf8", str(TOOLS / "bfl_start.py"),
                   "--repo", str(repo or self.repo), "--worktree-root", str(self.trees),
                   "--root", str(self.root), "--json"]
        if published:
            command.extend(["--published-version", "v3.2.10"])
            if with_commit:
                command.extend(["--published-commit", self.git("rev-parse", "v3.2.10^{commit}")])
        result = subprocess.run([*command, *args], capture_output=True, text=True)
        self.assertEqual(result.returncode, int(fail), result.stdout + result.stderr)
        return json.loads(result.stdout)

    def test_numeric_offline_plan_and_modes(self):
        result = self.invoke(published=False)
        self.assertEqual(result["version"], "3.2.11")
        self.assertIsNone(result["publishedVersion"])
        self.assertEqual(self.invoke("--kind", "Minor")["version"], "3.3.0")
        result = self.invoke("--kind", "Hotfix", "--issue", "15", "--version", "3.2.12")
        self.assertEqual(result["branch"], "codex/issue-15-3.2.12")
        self.assertEqual(Path(result["path"]), self.trees / "issue-15-3-2-12" / "BetterFriendlist")
        self.git("commit", "--allow-empty", "-m", "unreleased")
        hotfix = self.invoke("--kind", "Hotfix")
        self.assertEqual(hotfix["mainAheadCommit"], self.git("rev-parse", "HEAD"))
        self.assertEqual(hotfix["baseCommit"], self.git("rev-parse", "v3.2.10"))
        self.invoke("--create", "--kind", "Hotfix", "--base-ref", "main", fail=True)
        self.assertEqual(self.invoke("--base-ref", "main")["status"], "planned")
        self.assertFalse(self.trees.exists())
        self.assertEqual(self.git("status", "--short"), "")

    def test_block_invalid_release_base_lock_and_version(self):
        self.invoke("--create", published=False, fail=True)
        self.invoke("--create", with_commit=False, fail=True)
        self.invoke("--create", "--published-commit", self.git("rev-parse", "--short", "HEAD"), fail=True)
        self.invoke("--create", "--published-version", "3.2.9", fail=True)
        self.invoke("--create", "--published-commit", "0" * 40, fail=True)
        self.invoke("--create", "--version", "3.2.10", fail=True)
        self.invoke("--create", "--version", "../../bad", fail=True)
        self.git("branch", "old")
        self.git("commit", "--allow-empty", "-m", "release")
        self.git("update-ref", "refs/tags/v3.2.10", "HEAD")
        self.invoke("--create", "--base-ref", "old", fail=True)
        with start.exclusive_start(self.repo):
            self.invoke("--create", fail=True)
        self.assertFalse(self.trees.exists())

    def test_attach_then_initialize_idempotent(self):
        (self.repo / "unrelated").write_text("keep")
        target = Path(self.invoke("--create")["path"])
        self.assertEqual((target / start.MAIN).read_bytes(), TOC)
        self.invoke("--initialize", repo=target, with_commit=False, fail=True)
        self.invoke("--create", fail=True)
        other = self.invoke("--issue", "11", fail=True)
        self.assertEqual(other["status"], "blocked")
        self.assertEqual(other["existingWorktrees"][0]["path"], str(target))
        self.invoke("--initialize", fail=True)
        self.assertEqual(self.invoke("--create", "--reuse")["status"], "reused")
        result = self.invoke("--initialize", repo=target)
        self.assertCountEqual(result["changedFiles"], [start.MAIN, start.BRIDGE, COMPANION, start.LOG])
        for filename in (start.MAIN, start.BRIDGE, COMPANION):
            self.assertEqual((target / filename).read_bytes(), TOC.replace(b"3.2.10", b"3.2.11"))
        for filename in (QA, THIRD_PARTY):
            self.assertEqual((target / filename).read_bytes(), TOC)
        self.assertEqual((target / start.LOG).read_bytes(), LOG.replace(b"## [3", b"## [DRAFT]\n\n## [3"))
        self.assertEqual(self.invoke("--initialize", repo=target)["status"], "unchanged")
        self.assertEqual(self.git("status", "--short"), "?? unrelated")
        self.assertEqual(self.git("rev-parse", "HEAD"), self.git("rev-parse", "HEAD", repo=target))

    def test_initialization_rejects_rebinding_head_in_advanced_target(self):
        created = self.invoke("--create", "--base-ref", "HEAD")
        target = Path(created["path"])
        self.git("commit", "--allow-empty", "-m", "unreviewed", repo=target)
        self.invoke("--initialize", "--base-ref", "HEAD", repo=target, fail=True)
        self.invoke("--initialize", "--base-ref", created["baseCommit"], repo=target, fail=True)
        self.assertEqual(self.git("status", "--short", repo=target), "")

    def test_initialization_uses_pinned_base_when_main_advances(self):
        self.git("commit", "--allow-empty", "-m", "reviewed")
        created = self.invoke("--create", "--base-ref", "main")
        target = Path(created["path"])
        self.invoke("--initialize", "--base-ref", "main", repo=target, fail=True)
        self.git("commit", "--allow-empty", "-m", "new main")
        result = self.invoke("--initialize", "--base-ref", created["baseCommit"], repo=target)
        self.assertEqual(result["status"], "initialized")

    def test_continue_beta_and_prepare_stable(self):
        for name in (start.MAIN, start.BRIDGE, COMPANION):
            (self.repo / name).write_bytes(TOC.replace(b"3.2.10", b"3.3.0-beta1"))
        (self.repo / start.LOG).write_bytes(LOG.replace(b"## [3", b"## [3.3.0-beta1] - 2026-01-02\n\n## [3"))
        self.git("commit", "-am", "beta")
        self.git("update-ref", "refs/tags/v3.3.0-beta1", "HEAD")
        beta = self.git("rev-parse", "HEAD")
        self.assertEqual(self.invoke("--kind", "Hotfix")["baseRef"], "refs/tags/v3.2.10")
        self.assertEqual(self.invoke("--kind", "Stable")["baseCommit"], beta)
        for mode in ("Minor", "Patch", "Hotfix"):
            self.assertEqual(self.invoke("--kind", mode, "--version", "3.3.0", fail=True)["status"], "blocked")
        plan = self.invoke("--version", "3.3.0-beta2")
        self.assertEqual(plan["kind"], "Beta")
        self.assertEqual(plan["baseCommit"], beta)
        self.invoke("--kind", "Beta", "--create", fail=True)
        self.invoke("--kind", "Beta", "--create", "--beta-commit", "0" * 40, fail=True)
        self.invoke("--kind", "Hotfix", "--version", "3.3.0-beta2", fail=True)
        self.invoke("--kind", "Beta", "--base-ref", "v3.2.10", fail=True)
        opts = ["--kind", "Beta", "--beta-commit", beta, "--base-ref", beta]
        created = self.invoke(*opts, "--create")
        self.assertEqual(created["version"], "3.3.0-beta2")
        target = Path(created["path"])
        self.invoke(*opts, "--initialize", repo=target)
        self.assertIn(b"3.3.0-beta2", (target / COMPANION).read_bytes())
        self.assertIn(b"## [DRAFT]\n\n## [3.3.0-beta1]", (target / start.LOG).read_bytes())
        self.assertEqual(self.invoke("--kind", "Beta", fail=True)["status"], "blocked")
        self.assertEqual(self.git("status", "--short"), "")

    def test_first_beta_uses_stable_and_rejects_bad_series(self):
        self.assertEqual(self.invoke("--version", "3.3.0-beta1")["baseRef"], "refs/tags/v3.2.10")
        for value in ("3.3.0-beta0", "3.3.0-beta2", "3.2.10-beta1"):
            self.invoke("--version", value, fail=True)
        self.invoke("--kind", "Stable", fail=True)

    def test_existing_draft_and_partial_failure(self):
        draft = LOG.replace(b"## [3", b"## [DRAFT]\n\nApproved text\n\n## [3")
        self.assertEqual(start.align(start.LOG, draft, "3.2.10", "3.2.11"), draft)
        for malformed in (TOC + TOC, b"", b"## Version: 3.3.0"):
            with self.assertRaises(ValueError):
                start.align(start.MAIN, malformed, "3.2.10", "3.2.11")
        original = os.replace

        def fail_second(source, dest):
            if dest.name == start.LOG:
                raise PermissionError("locked")
            original(source, dest)

        with patch.object(os, "replace", fail_second), self.assertRaises(PermissionError):
            start.apply_changes(self.repo, {start.MAIN: (TOC, b"changed"), start.LOG: (LOG, b"draft")})
        self.assertEqual(self.git("status", "--short"), "")

    def test_collisions_dirty_target_and_advanced_branch(self):
        self.git("branch", "feature/3.2.11-dev")
        self.invoke("--create", "--issue", "1", fail=True)
        target = Path(self.invoke("--create", "--kind", "Minor")["path"])
        self.git("worktree", "lock", str(target))
        self.invoke("--initialize", "--kind", "Minor", repo=target, fail=True)
        self.git("worktree", "unlock", str(target))
        (target / "pending").write_text("keep")
        plan = self.invoke("--kind", "Minor", fail=True)
        self.assertTrue(plan["existingWorktrees"][0]["dirty"])
        self.assertEqual(plan["existingWorktrees"][0]["tocVersion"], "3.2.10")
        self.assertNotIn("-Reuse", str(plan["conflicts"]))
        self.invoke("--create", "--kind", "Minor", "--reuse", fail=True)
        self.invoke("--initialize", "--kind", "Minor", repo=target, fail=True)
        self.git("add", "pending", repo=target)
        self.git("commit", "-m", "advanced", repo=target)
        self.invoke("--initialize", "--kind", "Minor", repo=target, fail=True)
        self.assertEqual((target / start.MAIN).read_bytes(), TOC)

    @unittest.skipUnless(shutil.which("pwsh"), "Requires PowerShell")
    def test_powershell_fails_when_python_is_missing(self):
        result = subprocess.run([
            shutil.which("pwsh"), "-NoProfile", "-File", str(TOOLS / "BFL-StartDevelopment.ps1"),
            "-Repo", str(self.repo), "-Root", str(self.root), "-Json",
        ], cwd=self.root, env=dict(os.environ, PATH=str(self.root)), capture_output=True)
        self.assertIn(b"python", result.stderr.lower())
        self.assertNotEqual(result.returncode, 0)

    @unittest.skipUnless(shutil.which("pwsh"), "Requires PowerShell")
    def test_powershell_entrypoint(self):
        plan = subprocess.check_output([
            "pwsh", "-NoProfile", "-File", str(TOOLS / "BFL-StartDevelopment.ps1"),
            "-Repo", str(self.repo), "-Root", str(self.root), "-Type", "Minor", "-Json",
        ])
        self.assertEqual(Path(json.loads(plan)["path"]),
                         self.trees / "BetterFriendlist" / "3-3-0" / "BetterFriendlist")
        self.assertFalse(self.trees.exists())
        result = subprocess.check_output([
            "pwsh", "-NoProfile", "-File", str(TOOLS / "BFL-StartDevelopment.ps1"),
            "-Repo", str(self.repo), "-Root", str(self.root), "-WorktreeRoot", str(self.trees), "-Type", "Minor",
            "-PublishedVersion", "v3.2.10", "-PublishedCommit", self.git("rev-parse", "HEAD"),
            "-Create", "-Json",
        ])
        self.assertEqual(json.loads(result)["status"], "created")
        self.assertEqual(Path(json.loads(result)["path"]), self.trees / "3-3-0" / "BetterFriendlist")


if __name__ == "__main__":
    unittest.main()
