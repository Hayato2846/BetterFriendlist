"""Exercise local context and handoffs only in disposable Git repositories."""

from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPT = Path(__file__).resolve().parents[1] / "bfl_context.py"


class ContextTests(unittest.TestCase):
    def setUp(self):
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
            self.assertFalse(os.getenv(key), f"Clear {key} before running isolated Git tests")
        temp = tempfile.TemporaryDirectory(prefix="bfl context ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.repo, self.peer = self.root / "current", self.root / "peer"
        self.repo.mkdir()
        self.git("init", "-b", "main")
        self.git("config", "core.hooksPath", str(self.root / "no-hooks"))
        self.git("config", "tag.gpgsign", "false")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "commit.gpgsign", "false")
        (self.repo / "BetterFriendlist.toc").write_text("## Version: 1.2.10\n")
        (self.repo / "shared file").write_text("initial")
        self.git("add", ".")
        self.git("commit", "-m", "base")
        self.git("tag", "v1.2.9")
        self.git("worktree", "add", "-b", "peer", str(self.peer))
        self.git("switch", "-c", "feature")
        self.git("commit", "--allow-empty", "-m", "release")
        self.git("tag", "-a", "v1.2.10", "-m", "release")
        self.git("tag", "v9.0.0-rc")
        self.claim = ("--task", "issue-1", "--scope", "test", "--next", "review", "--file", "Modules/")

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, capture_output=True, check=True)

    def invoke(self, action="read", *args, repo=None, as_json=True, env=None):
        output = ["--json"] if as_json else []
        return subprocess.run([sys.executable, "-B", "-X", "utf8", str(SCRIPT), action, *output, "--root", str(self.root),
                               "--repo", str(repo or self.repo), *args], cwd=self.root, capture_output=True,
                              encoding="utf-8", timeout=30, env=env)

    def data(self, *args, **kwargs):
        result = self.invoke(*args, **kwargs)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_context_prioritizes_guide_drift_and_identifies_helper(self):
        (self.repo / "AGENTS.md").write_text("parallel guide\n")
        data = self.data()
        self.assertIn("AGENTS.md", data["guidanceDiff"])
        self.assertEqual(Path(data["helper"]), SCRIPT)
        self.assertEqual(data["primary"]["path"], str(self.repo))
        self.assertEqual(data["primary"]["branch"], "feature")
        self.assertIn("AGENTS.md", self.invoke(as_json=False).stdout)

    def test_inventory_is_read_only_and_detects_staged_untracked_and_renamed(self):
        self.git("mv", "shared file", "renamed")
        (self.peer / "shared file").write_text("modified")
        for root in (self.repo, self.peer):
            (root / "extra file").write_text("extra")
        index = (self.repo / ".git/index").stat().st_mtime_ns
        data = self.data()
        self.assertEqual(data["version"], "1.2.10")
        self.assertEqual(data["base"]["tag"], "v1.2.10")
        self.assertEqual(data["latestStable"]["vsMain"], {"ahead": 1, "behind": 0})
        changes = {r["path"]: {c["xy"] for c in r["changes"]} for r in data["overlaps"]}
        self.assertEqual(changes, {"shared file": {"R ", " M"}, "extra file": {"??"}})
        self.assertEqual(self.data("read", "--file", "renamed")["overlaps"][0]["path"], "renamed")
        self.assertFalse((self.root / "workflow").exists())
        self.assertEqual((self.repo / ".git/index").stat().st_mtime_ns, index)

    def test_case_only_rename_counts_distinct_worktrees(self):
        self.git("mv", "shared file", "temporary name")
        self.git("mv", "temporary name", "Shared File")
        self.assertEqual(self.data()["overlaps"], [])
        target = self.data("read", "--file", "SHARED FILE")["overlaps"][0]
        self.assertEqual(target["worktreeCount"], 1)
        self.assertEqual({c["path"] for c in target["changes"]}, {"shared file", "Shared File"})
        (self.peer / "shared file").write_text("modified")
        self.assertEqual(self.data()["overlaps"][0]["worktreeCount"], 2)

    def test_git_overrides_cannot_redirect_inventory_or_claim(self):
        env = dict(os.environ, GIT_DIR=str(self.repo / ".git"), GIT_WORK_TREE=str(self.repo))
        for result in (self.invoke(env=env), self.invoke("claim", *self.claim, env=env)):
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("GIT_DIR", result.stderr)
        self.assertFalse((self.root / "workflow").exists())

    def test_old_handoff_requires_explicit_branch_even_when_head_changed(self):
        self.git("switch", "--detach")
        handoff = self.data("claim", *self.claim)["handoffs"][0]
        self.assertIsNone(handoff["branch"])
        self.git("commit", "--allow-empty", "-m", "change")
        file = next((self.root / "workflow/handoffs").glob("*.json"))
        row = json.loads(file.read_text())
        del row["branch"]
        file.write_text(json.dumps(row))
        summary = self.invoke(as_json=False)
        self.assertEqual(summary.returncode, 0, summary.stderr)
        self.assertIn("branch", summary.stdout)
        row["branch"] = 42
        file.write_text(json.dumps(row))
        self.assertEqual(self.data()["handoffs"], [])

    def test_owner_collision_expiry_and_reclaim(self):
        self.data("claim", *self.claim)
        self.assertNotEqual(self.invoke("claim", *self.claim, "--task", "other").returncode, 0)
        self.assertNotEqual(self.invoke("update", "--status", "done", "--task", "other", "--next", "ok").returncode, 0)
        self.assertNotEqual(self.invoke("claim", *self.claim, "--task", "other", "--file", "modules/x",
                                        repo=self.peer).returncode, 0)
        self.data("update", "--task", "issue-1", "--status", "paused", "--next", "resume")
        file = next((self.root / "workflow/handoffs").glob("*.json"))
        row = json.loads(file.read_text())
        self.assertEqual(row["files"], ["Modules/"])
        row["updatedUtc"] = "2000-01-01T00:00:00+00:00"
        file.write_text(json.dumps(row))
        self.assertTrue(self.data()["handoffs"][0]["stale"])
        self.assertNotEqual(self.invoke("claim", *self.claim, "--task", "other").returncode, 0)
        self.data("claim", *self.claim, "--task", "other", "--replace", "issue-1")
        self.data("update", "--task", "other", "--status", "done", "--next", "closed")
        self.data("claim", *self.claim, repo=self.peer)
        self.assertNotEqual(self.invoke("claim", *self.claim, "--file", "../unsafe").returncode, 0)

    def test_concurrent_claim_and_bad_records(self):
        with ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(lambda repo: self.invoke("claim", *self.claim, repo=repo), [self.repo, self.peer]))
        self.assertEqual(sum(r.returncode == 0 for r in results), 1)
        file = next((self.root / "workflow/handoffs").glob("*.json"))
        file.write_text("{")
        self.assertTrue(any(str(file) in w for w in self.data()["warnings"]))
        self.assertNotEqual(self.invoke("claim", *self.claim).returncode, 0)
        self.assertEqual(file.read_text(), "{")

    def test_missing_checkout_cannot_be_mistaken_for_clean(self):
        self.data("claim", *self.claim, repo=self.peer)
        self.peer.rename(self.root / "moved")
        data = self.data()
        missing = next(t for t in data["worktrees"] if t["path"] == str(self.peer))
        self.assertIn(str(self.peer), missing["error"])
        self.assertEqual(missing["action"], "needs decision")
        self.assertTrue(data["handoffs"][0]["stale"])

    def test_head_change_marks_handoff_stale_until_owner_refreshes(self):
        self.data("claim", *self.claim)
        self.git("commit", "--allow-empty", "-m", "change")
        self.assertTrue(self.data()["handoffs"][0]["stale"])
        self.assertFalse(self.data("update", *self.claim, "--status", "active")["handoffs"][0]["stale"])
        self.git("switch", "-c", "another")
        self.assertNotEqual(self.invoke("update", *self.claim, "--status", "done").returncode, 0)

    def test_long_deployment_path(self):
        directory = self.root / "workflow" / "deployments" / "retail" / ("a" * 64)
        if os.name == "nt":
            directory = Path("\\\\?\\" + str(directory))
        directory.mkdir(parents=True)
        path = directory / ("20261215T000000-" + "0" * 155 + ".json")
        self.addCleanup(path.unlink, missing_ok=True)
        self.assertGreater(len(str(path)), 260)
        path.write_text(json.dumps(dict(schemaVersion=1, client="retail", status="success")))
        self.assertEqual(self.data()["deployments"][0]["client"], "retail")

    def test_source_failures_and_pending_impacts_are_visible_in_summary(self):
        (self.root / "references").mkdir()
        script = self.root / SCRIPT.name
        script.write_bytes(SCRIPT.read_bytes())
        payload = {"failed": 1, "sources": [
            {"branch": "live", "freshness": "fresh", "version": "12.1.7", "error": "dirty checkout"},
            {"branch": "forever-ptr", "pending_impacts": [{"base": "a", "head": "b"}]},
        ]}
        (self.root / "bfl_wow_ui.py").write_text(f"print({json.dumps(payload)!r})\nraise SystemExit(1)\n")
        summary = subprocess.check_output([sys.executable, "-B", str(script), "read",
                                           "--repo", str(self.repo), "--root", str(self.root)], text=True)
        self.assertIn("live: dirty checkout", summary)
        self.assertIn("forever-ptr: 1 pending impact", summary)

    def test_historical_evidence_and_unavailable_sources(self):
        (self.root / "references").mkdir()
        for name in ("focused-tests/hash", "checks/hash", "deployments/retail/client/20250101",
                     "deployments/retail/client/20250102", "deployments/retail/alternate/20250101"):
            path = self.root / "workflow" / (name + ".json")
            path.parent.mkdir(parents=True, exist_ok=True)
            status = "success" if name.startswith("deployments/") else "passed"
            path.write_text(json.dumps(dict(schemaVersion=1, repository=str(self.repo), timestampUtc="time",
                                            status="failed" if name.endswith("02") else status, branch="old",
                                            gitSha="old", client="retail", operation="ReadyForQA",
                                            runId="fixture-run", qaRunId="fixture-run", inputFingerprint="input-hash",
                                            clientRoot=str(self.root / path.parent.name / "_retail_"),
                                            fingerprint="hash", tests=["test"], logPath="fixture-qa.log")))
        data = self.data()
        self.assertEqual(data["qa"]["operation"], "ReadyForQA")
        self.assertEqual(data["deployments"][0]["qaRunId"], data["qa"]["runId"])
        self.assertEqual(data["focusedTests"][0]["tests"], ["test"])
        self.assertEqual([r["status"] for r in data["deployments"]], ["success", "failed"])
        for record in [data["qa"], *data["focusedTests"], *data["deployments"]]:
            self.assertTrue(record["historical"])
            self.assertEqual(record["verification"], "unverified")
        text = self.invoke(as_json=False)
        self.assertEqual(text.returncode, 0, text.stderr)
        self.assertIn("fixture-qa.log", text.stdout)
        self.assertIn("fixture-run", text.stdout)
        self.assertIn("input-hash", text.stdout)
        for root in ("client", "alternate"):
            self.assertIn(str(self.root / root / "_retail_"), text.stdout)
        self.assertTrue(data["warnings"])
        self.assertIsNone(self.data(repo=self.peer)["qa"])


if __name__ == "__main__":
    unittest.main()
