"""Exercise the actual PowerShell entry points in a private local Git fixture."""

import json
from pathlib import Path
import shutil
import subprocess
import unittest

import test_bfl_start as fixtures


class Workflow(unittest.TestCase):
    def setUp(self):
        self.fixture = fixtures.StartTests()
        self.addCleanup(self.fixture.doCleanups)
        self.fixture.setUp()
        self.root = self.fixture.root
        self.repo = self.fixture.repo
        self.target = self.fixture.trees / "3-2-11" / "BetterFriendlist"

    def run_tool(self, name, *args, fail=False):
        result = subprocess.run(
            ["pwsh", "-NoProfile", "-File", str(fixtures.TOOLS / f"BFL-{name}.ps1"),
             *map(str, args), "-Json"], cwd=self.repo, text=True, encoding="utf-8",
            capture_output=True, timeout=60)
        self.assertEqual(result.returncode, int(fail), result.stdout + result.stderr)
        return json.loads(result.stdout)

    def test_create_initialize_handoff_and_recheck(self):
        options = ["-Root", self.root, "-WorktreeRoot", self.fixture.trees, "-Type", "Patch",
                   "-PublishedVersion", "v3.2.10", "-PublishedCommit", self.fixture.git("rev-parse", "HEAD")]
        plan = self.run_tool("StartDevelopment", *options)
        self.assertEqual(plan["status"], "planned")
        self.assertFalse(self.target.exists())
        options.extend(["-BaseRef", plan["baseCommit"]])
        created = self.run_tool("StartDevelopment", *options, "-Create")
        self.assertEqual(created["baseCommit"], plan["baseCommit"])
        self.assertEqual(Path(created["path"]), self.target)
        self.assertEqual(self.fixture.git("branch", "--show-current", repo=self.target), created["branch"])
        init = [*options, "-Initialize", "-Repo", self.target]
        self.assertEqual(self.run_tool("StartDevelopment", *init)["status"], "initialized")
        self.assertEqual(self.run_tool("StartDevelopment", *init)["status"], "unchanged")
        context = ["-Repo", self.target, "-Root", self.root, "-TaskId", "example"]
        claim = self.run_tool("Context", *context, "-Action", "Claim", "-Files", "Modules/",
                              "-Scope", "Test", "-NextStep", "Review")
        self.assertEqual(claim["version"], "3.2.11")
        self.assertTrue(any(tree["tocVersion"] == "3.2.11" for tree in claim["worktrees"]))
        self.assertEqual(claim["handoffs"][0]["status"], "active")
        blocked = self.run_tool("StartDevelopment", *options, "-Create", "-Reuse", fail=True)
        self.assertIn("handoff example", " ".join(blocked["conflicts"]))
        for state in ("paused", "done"):
            record = self.run_tool("Context", *context, "-Action", "Update", "-Status", state,
                                   "-NextStep", "Review")
            self.assertEqual(record["handoffs"][0]["status"], state)
        self.assertEqual(self.run_tool("StartDevelopment", *options, "-Create", "-Reuse")["status"], "reused")
        self.assertEqual(self.fixture.git("status", "--short"), "")

    def test_qa_reports_failed_attempt_after_success(self):
        tools = self.repo / "tools"
        tools.mkdir(exist_ok=True)
        script = fixtures.TOOLS / "BFL-ReadyForQA.ps1"
        for name in ("ReviewCheck", "PreCommitDelta", "BranchTriage", "PackageCheck"):
            (tools / f"BFL-{name}.ps1").write_text("exit 0\n", encoding="utf-8")
        for state in ("passed", "failed"):
            if state == "failed":
                (tools / "BFL-ReviewCheck.ps1").write_text("exit 7\n", encoding="utf-8")
            result = subprocess.run(
                ["pwsh", "-NoProfile", "-File", str(script), "-ReportRoot", str(self.root)],
                cwd=self.repo, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode == 0, state == "passed", result.stdout + result.stderr)
            row = self.run_tool("Context", "-Root", self.root, "-Repo", self.repo)["qa"]
            self.assertEqual(row["status"], state)
            self.assertTrue(row["historical"])
            self.assertEqual(row["verification"], "unverified")

    def test_compact_qa_retains_diagnostics_and_real_exit_status(self):
        tools = self.repo / "tools"
        tools.mkdir(exist_ok=True)
        for name in ("PreCommitDelta", "BranchTriage", "PackageCheck"):
            (tools / f"BFL-{name}.ps1").write_text(f"Write-Host '{name} detail'\nexit 0\n")
        (tools / "BFL-BranchTriage.ps1").write_text(
            "[pscustomobject]@{Branch='codex/fixture'; Head='b124bba'} | Format-Table\nexit 0\n")
        for result in ("exit 0", "exit 7", "throw 'review exception'"):
            with self.subTest(result=result):
                (tools / "BFL-ReviewCheck.ps1").write_text(
                    "param([string]$SmokeMode, [switch]$SkipPackageCheck)\n"
                    "if ($SmokeMode -ne 'Full' -or -not $SkipPackageCheck) { throw 'Incorrect scope' }\n"
                    "Write-Host 'review diagnostic'\nWrite-Warning 'check guard'\n"
                    "Write-Host 'Checked locales: 11'\n"
                    "Write-Output '[OK] Smoke tests: 70/70 passed; 0 failed; 0 excluded by mode.'\n"
                    + result + "\n")
                run = subprocess.run(
                    ["pwsh", "-NoProfile", "-File", str(fixtures.TOOLS / "BFL-ReadyForQA.ps1"),
                     "-ReportRoot", str(self.root), "-Compact"], cwd=self.repo, text=True,
                    capture_output=True, timeout=30)
                self.assertEqual(run.returncode == 0, result == "exit 0", run.stdout + run.stderr)
                self.assertIn("check guard", run.stdout)
                self.assertNotIn("PackageCheck detail", run.stdout)
                if run.returncode:
                    self.assertIn("review diagnostic", run.stdout)
                else:
                    self.assertIn("70/70", run.stdout)
                    self.assertIn("Checked locales: 11", run.stdout)
                    self.assertNotIn("review diagnostic", run.stdout)
                history = next((self.root / "workflow/checks").glob("*.json"))
                record = json.loads(history.read_text())
                self.assertEqual(record["status"], "failed" if run.returncode else "passed")
                log = Path(record["logPath"]).read_text(encoding="utf-8")
                for detail in ("codex/fixture", "b124bba", "PreCommitDelta", "PackageCheck", "review diagnostic"):
                    self.assertIn(detail, log)
                if result.startswith("throw"):
                    self.assertIn("review exception", log)

    def test_package_failures_stop_compact_qa_immediately(self):
        tools = self.repo / "tools"
        tools.mkdir(exist_ok=True)
        shutil.copyfile(fixtures.TOOLS / "BFL-PackageCheck.ps1", tools / "BFL-PackageCheck.ps1")
        checker = self.repo / "Utils/pre-commit-check.py"
        checker.parent.mkdir()
        checker.write_text("print('fixture failure detail')\nraise SystemExit(4)\n")
        path = self.repo / "CHANGELOG.md"
        for case in ("python", "unstaged", "staged"):
            with self.subTest(case=case):
                if case == "unstaged":
                    path.write_bytes(path.read_bytes() + b"bad whitespace  \n")
                if case == "staged":
                    self.fixture.git("add", path.name)
                run = subprocess.run(
                    ["pwsh", "-NoProfile", "-File", str(fixtures.TOOLS / "BFL-ReadyForQA.ps1"),
                     "-ReportRoot", str(self.root), "-Compact", "-SkipBranchTriage"],
                    cwd=self.repo, text=True, capture_output=True, timeout=30)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn("[FAIL] Package check", run.stdout)
                self.assertNotIn("Release package metadata", run.stdout)
                self.assertIn("fixture failure detail" if case == "python" else "trailing whitespace", run.stdout)

    def test_skill_drift_is_read_only(self):
        skills = self.root / "staged skills"
        check = ["WorkflowCheck", "-SkillsRoot", skills]
        report = self.run_tool(*check, fail=True)
        self.assertFalse(skills.exists())
        self.assertEqual(report["failed"], report["checked"])
        for row in report["files"]:
            target = Path(row["installed"])
            self.assertTrue(target.is_relative_to(skills))
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(row["source"], target)
        self.assertEqual(self.run_tool(*check)["failed"], 0)
        target.write_text("changed", encoding="utf-8")
        self.assertEqual(self.run_tool(*check, fail=True)["failed"], 1)
        self.assertEqual(target.read_text(encoding="utf-8"), "changed")


if __name__ == "__main__":
    unittest.main()
