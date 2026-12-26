"""Exercise the actual PowerShell entry points in a private local Git fixture."""

import json
import os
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
        base = self.fixture.git("rev-parse", "HEAD")
        (self.repo / "committed.lua").write_text("return true")
        self.fixture.git("add", "committed.lua")
        self.fixture.git("commit", "-m", "committed input")
        for name in ("ReviewCheck", "PreCommitDelta", "BranchTriage", "PackageCheck"):
            (tools / f"BFL-{name}.ps1").write_text("exit 0\n", encoding="utf-8")
        attempts = []
        for state in ("passed", "passed", "failed"):
            if state == "failed":
                (tools / "BFL-ReviewCheck.ps1").write_text("exit 7\n", encoding="utf-8")
            result = subprocess.run(
                ["pwsh", "-NoProfile", "-File", str(script), "-ReportRoot", str(self.root), "-BaseRef", "v3.2.10"],
                cwd=self.repo, capture_output=True, text=True, timeout=30)
            self.assertEqual(result.returncode == 0, state == "passed", result.stdout + result.stderr)
            row = self.run_tool("Context", "-Root", self.root, "-Repo", self.repo)["qa"]
            self.assertEqual(row["status"], state)
            self.assertTrue(row["historical"])
            self.assertEqual(row["verification"], "unverified")
            attempts.append(row)
        self.assertEqual(len({row.get("runId") for row in attempts}), 3)
        self.assertEqual(attempts[0]["inputFingerprint"], attempts[1]["inputFingerprint"])
        self.assertNotEqual(attempts[0]["inputFingerprint"], attempts[2]["inputFingerprint"])
        for row in attempts:
            path = self.root / "workflow/checks/runs" / (row["runId"] + ".json")
            archived = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(archived["status"], row["status"])
            self.assertEqual(archived["baseCommit"], base)
            self.assertIn("committed.lua", archived["inputs"]["changedFiles"])
            self.assertEqual(archived["steps"][-1]["status"], row["status"])
            self.assertGreaterEqual(archived["steps"][-1]["seconds"], 0)
            self.assertIn("python", archived["inputs"]["toolVersions"])

    def test_qa_stops_before_deployment_on_worktree_or_index_change(self):
        tools = self.repo / "tools"
        script = fixtures.TOOLS / "BFL-ReadyForQA.ps1"
        marker = self.root / "deploy-id"
        (tools / "BFL-Deploy.ps1").write_text(
            "param($QARunId, $QAInputCheck)\n"
            "if (Test-Path ../simulate-drift) { Set-Content changed.lua 'return 2' }\n"
            "& $QAInputCheck\nSet-Content ../deploy-id $QARunId\nexit 0\n")
        for mutation in ("Set-Content changed.lua 'return 1'", "git add changed.lua", "Set-Content ../simulate-drift 1", ""):
            with self.subTest(mutation=mutation):
                (self.root / "simulate-drift").unlink(missing_ok=True)
                (tools / "BFL-ReviewCheck.ps1").write_text(mutation + "\nexit 0\n")
                run = subprocess.run(
                    ["pwsh", "-NoProfile", "-File", str(script), "-ReportRoot", str(self.root),
                     "-BaseRef", "HEAD", "-DeployClient", "retail", "-SkipPackageCheck",
                     "-SkipPreCommitDelta", "-SkipBranchTriage", "-Compact"],
                    cwd=self.repo, capture_output=True, text=True, timeout=30)
                self.assertEqual(run.returncode == 0, not mutation, run.stdout + run.stderr)
                record = json.loads(next((self.root / "workflow/checks").glob("*.json")).read_text())
                self.assertEqual(record["inputsChanged"], bool(mutation))
                if mutation:
                    self.assertFalse(marker.exists())
                    self.assertEqual(record["status"], "failed")
                    self.assertNotEqual(record["inputFingerprint"], record["observedInputFingerprint"])
                    self.assertIn("QA inputs changed", Path(record["logPath"]).read_text())
                else:
                    self.assertEqual(marker.read_text().strip(), record["runId"])

    def run_isolated_qa(self, *args, **env):
        return subprocess.run(
            ["pwsh", "-NoProfile", "-File", str(fixtures.TOOLS / "BFL-ReadyForQA.ps1"),
             "-ReportRoot", str(self.root), "-SkipPackageCheck", "-SkipPreCommitDelta",
             "-SkipBranchTriage", *args], env=dict(os.environ, **env),
            cwd=self.repo, capture_output=True, text=True, timeout=30)

    def test_qa_refuses_overridden_index(self):
        (self.repo / "tools/BFL-ReviewCheck.ps1").write_text("exit 0")
        run = self.run_isolated_qa(GIT_INDEX_FILE=str(self.repo / ".git/index"))
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("GIT_INDEX_FILE", run.stderr)

    def test_qa_refuses_unwritable_history_before_deploy_and_preserves_original_error(self):
        tools = self.repo / "tools"
        (tools / "BFL-Deploy.ps1").write_text("Set-Content ../deployed 1\nexit 0")
        for result, args in (("exit 0", ("-DeployClient", "retail")), ("exit 0", ()), ("throw 'original error'", ())):
            with self.subTest(result=result, args=args):
                (tools / "BFL-ReviewCheck.ps1").write_text(
                    "Rename-Item ../workflow/checks/runs saved\n"
                    "Set-Content ../workflow/checks/runs blocked\n" + result)
                run = self.run_isolated_qa(*args)
                self.assertNotEqual(run.returncode, 0)
                self.assertIn("Could not record local QA history", run.stdout + run.stderr)
                if "throw" in result:
                    self.assertIn("original error", run.stderr)
                self.assertFalse((self.root / "deployed").exists())
                (self.root / "workflow/checks/runs").unlink()
                (self.root / "workflow/checks/saved").rename(self.root / "workflow/checks/runs")

    def test_qa_handles_case_rename_and_pins_moving_performance_baseline(self):
        tools = self.repo / "tools"
        self.fixture.git("mv", "CHANGELOG.md", "intermediate.md")
        self.fixture.git("mv", "intermediate.md", "changelog.md")
        self.fixture.git("commit", "-m", "case-only rename")
        self.fixture.git("branch", "comparison")
        head = self.fixture.git("rev-parse", "HEAD")
        (tools / "BFL-ReviewCheck.ps1").write_text("git branch -f comparison HEAD~1\nexit 0")
        (tools / "bfl_performance.py").write_text(
            "from pathlib import Path\nimport sys\n"
            "Path('../baseline').write_text(sys.argv[sys.argv.index('--baseline-ref') + 1])")
        run = self.run_isolated_qa("-BaseRef", "HEAD~1", "-PerformanceOutput", "../performance",
                                   "-PerformanceBaselineRef", "comparison")
        self.assertTrue((self.root / "baseline").exists(), run.stdout + run.stderr)
        self.assertEqual((self.root / "baseline").read_text(), head)
        self.assertNotEqual(run.returncode, 0)
        record = json.loads(next((self.root / "workflow/checks").glob("*.json")).read_text())
        self.assertTrue(record["inputsChanged"])
        self.assertEqual(set(record["inputs"]["changedFiles"]) & {"CHANGELOG.md", "changelog.md"},
                         {"CHANGELOG.md", "changelog.md"})

    def test_qa_pins_full_selection_and_detects_dirty_reference_drift(self):
        tools = self.repo / "tools"
        script = fixtures.TOOLS / "BFL-ReadyForQA.ps1"
        source = self.root / "references/wow-ui-source-live"
        source.parent.mkdir()
        shutil.copytree(self.repo, source)
        revision = self.fixture.git("rev-parse", "HEAD", repo=source)
        (source / "version.txt").write_text("12.0.0.12345")
        (source / "local.lua").write_text("return 1")
        (tools / "BFL-FixtureSmoke.lua").write_text("return true")
        (tools / "BFL-SmokeTests.json").write_text(json.dumps({
            "schemaVersion": 1,
            "sources": {name: {"revision": revision} for name in ("live", "forever", "classic")},
            "tests": [{"file": "BFL-FixtureSmoke.lua", "arguments": ["{repo}", "{live}"]}]}))
        (tools / "BFL-ReviewCheck.ps1").write_text(
            "param($ReferenceRoot, [hashtable]$ReleaseEvidence)\n"
            "$ReleaseEvidence.review = 'called'\n"
            "Set-Content (Join-Path $ReferenceRoot 'wow-ui-source-live/local.lua') 'return 2'\nexit 0\n")
        run = subprocess.run(
            ["pwsh", "-NoProfile", "-Command",
             "$evidence = @{}; try { & '" + str(script).replace("'", "''") + "' -ReportRoot .. "
             "-ReferenceRoot ../references -SkipBranchTriage -SkipPackageCheck -SkipPreCommitDelta "
             "-ReleaseEvidence $evidence -BaseRef HEAD } finally { Write-Host $evidence.review }"],
            cwd=self.repo, capture_output=True, text=True, timeout=30)
        self.assertIn("called", run.stdout, run.stdout + run.stderr)
        self.assertNotEqual(run.returncode, 0)
        record = json.loads(next((self.root / "workflow/checks").glob("*.json")).read_text())
        self.assertTrue(record["inputsChanged"])
        self.assertEqual(record["inputs"]["selectedTests"], ["BFL-FixtureSmoke.lua"])
        self.assertEqual(record["inputs"]["references"]["live"]["revision"], revision)
        self.assertEqual(record["inputs"]["references"]["live"]["version"], "12.0.0.12345")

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
