"""Exercise the mapped source branches and layout changes against local Git fixtures."""

import contextlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import bfl_wow_ui as ui
from bfl_smoke import SmokeError, verify_pin


class BigWigsSources(unittest.TestCase):
    def setUp(self):
        for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY"):
            self.assertFalse(os.getenv(key), f"Clear {key} before running isolated Git tests")
        scratch = tempfile.TemporaryDirectory(prefix="bfl sources ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(scratch.cleanup)
        self.base = Path(scratch.name).resolve()
        self.origin = self.base / "origin"
        self.root = self.base / "wow-ui-source-classic"
        self.origin.mkdir()
        ui.git(self.origin, "init", "-b", "mists")
        self.commit("5.5.4.70631", "Interface/AddOns")
        ui.git(self.base, "clone", "--single-branch", self.origin.as_posix(), self.root.as_posix())

    def commit(self, title, addons, body="return 1\n"):
        file = self.origin / addons / "Blizzard_Test/Test.lua"
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(body, encoding="utf-8", newline="\n")
        ui.git(self.origin, "add", "--all")
        ui.git(self.origin, "-c", "user.name=Local Test", "-c", "user.email=test@example.invalid",
               "-c", "commit.gpgsign=false", "commit", "-m", title)

    def status(self):
        return ui.read_status(self.root, "classic", 72, self.origin.as_posix())

    def refresh(self):
        return ui.update(self.root, self.status(), 72, True, self.origin.as_posix())

    def prepare_impact(self):
        self.addon = self.base / "BetterFriendlist"
        self.addon.mkdir()
        ui.git(self.addon, "init", "-b", "main")
        (self.addon / "BetterFriendlist.toc").write_text("Shared.lua\nRelease.lua\n")
        (self.addon / "Shared.lua").write_text("SideTabTemplate()\n")
        (self.addon / "Release.lua").write_text("SideTabTemplate()\n")
        ui.git(self.addon, "add", ".")
        ui.git(self.addon, "-c", "user.name=Local Test", "-c", "user.email=test@example.invalid",
               "-c", "commit.gpgsign=false", "commit", "-m", "Published fixture")
        self.release = ui.git(self.addon, "rev-parse", "HEAD")
        (self.addon / "Release.lua").write_text("return true\n")
        (self.addon / "Local.lua").write_text("SideTabTemplate()\n")
        self.start = self.refresh()["head"]
        self.commit("5.5.4.70632", "Interface/AddOns", "function SideTabTemplate() end\n")
        self.end = self.refresh()["head"]

    def invoke(self, action, *options, fail=False):
        # Only the upstream URL differs from production. Run the real CLI and read both Git trees.
        args = ["bfl_wow_ui.py", action, "--branch", "classic", "--references", str(self.base),
                "--repo", str(self.addon), "--json", *options]
        read_status = ui.read_status
        output = io.StringIO()
        with patch.object(sys, "argv", args), contextlib.redirect_stdout(output), patch.object(
                ui, "read_status", side_effect=lambda *a: read_status(*a, upstream=self.origin.as_posix())):
            self.assertEqual(ui.main(), int(fail), output.getvalue())
        return json.loads(output.getvalue())["sources"][0]

    def test_release_and_dirty_checkout_are_both_compared(self):
        self.prepare_impact()
        row = self.invoke("Impact", "--from", self.start, "--published-commit", self.release)
        self.assertEqual(row["impact"]["findings"][0]["bfl"], [
            "checkout:Local.lua", "checkout:Shared.lua", "release:Release.lua", "release:Shared.lua"])
        self.assertEqual(ui.git(self.addon, "rev-parse", "HEAD"), self.release)
        self.assertIn("Local.lua", ui.git(self.addon, "status", "--porcelain"))
        with self.assertRaisesRegex(ui.SourceError, "full published commit SHA"):
            ui.inventory(self.addon, self.release[:8])
        tree = ui.git(self.addon, "rev-parse", "HEAD^{tree}")
        with self.assertRaisesRegex(ui.SourceError, "Resolve the published tag"):
            ui.inventory(self.addon, tree)

    def test_explicit_backfill_and_missing_release(self):
        # Simulate the original updater, which had no persistent queue.
        with patch.object(ui, "queue_impact"):
            self.prepare_impact()
        self.assertEqual(self.invoke("Status")["pending_impacts"], [])
        self.invoke("RetryImpact", "--from", self.start, "--published-commit", "a" * 40, fail=True)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            self.invoke("RetryImpact")
        self.assertEqual(self.invoke("Status")["pending_impacts"], [dict(base=self.start, head=self.end)])
        self.assertFalse(ui.pending_impacts(self.root, "live"))
        row = self.invoke("RetryImpact", "--published-commit", self.release)
        self.assertEqual(row["comparisons"][0]["base"], self.start)
        self.assertEqual(row["pending_impacts"], [])

    def test_failed_release_retried_after_unchanged_refresh_once(self):
        self.prepare_impact()
        expected = [dict(base=self.start, head=self.end)]
        failed = self.invoke("RetryImpact", "--published-commit", "a" * 40, fail=True)
        self.assertEqual(failed["pending_impacts"], expected)
        self.invoke("Impact", "--from", self.start)
        self.assertEqual(self.refresh()["result"], "unchanged")
        self.assertEqual(self.invoke("Status")["pending_impacts"], expected)
        row = self.invoke("RetryImpact", "--published-commit", self.release)
        self.assertEqual(row["pending_impacts"], [])
        self.assertEqual(len(row["comparisons"]), 1)
        self.assertEqual(row["comparisons"][0]["base"], self.start)
        self.assertIn("release:Release.lua", row["comparisons"][0]["findings"][0]["bfl"])
        self.assertIn("checkout:Local.lua", row["comparisons"][0]["findings"][0]["bfl"])
        self.assertEqual(self.invoke("RetryImpact", "--published-commit", self.release)["comparisons"], [])
        self.assertEqual(self.invoke("RetryImpact", "--from", self.start,
                                     "--published-commit", self.release)["comparisons"], [])

    def test_queued_deltas_survive_later_updates_and_partial_failure(self):
        self.prepare_impact()
        self.commit("5.5.4.70633", "Interface/AddOns", "return 1\n")
        newest = self.refresh()["head"]
        self.assertEqual(len(self.invoke("Status")["pending_impacts"]), 2)
        original = ui.impact

        def partial(root, base, head, index):
            if base == self.start:
                raise ui.SourceError("Interrupted comparison")
            return original(root, base, head, index)

        with patch.object(ui, "impact", side_effect=partial):
            row = self.invoke("RetryImpact", "--published-commit", self.release, fail=True)
        self.assertEqual(row["pending_impacts"], [dict(base=self.start, head=self.end)])
        self.assertEqual(row["comparisons"][0]["head"], newest)
        with patch.object(ui, "complete_impact", side_effect=OSError("cannot write receipt")):
            row = self.invoke("RetryImpact", "--published-commit", self.release, fail=True)
        self.assertEqual(len(row["pending_impacts"]), 1)
        row = self.invoke("RetryImpact", "--published-commit", self.release)
        self.assertEqual(row["comparisons"][0]["head"], self.end)
        self.assertEqual(row["pending_impacts"], [])

    def test_no_fast_forward_without_durable_request(self):
        start = self.refresh()["head"]
        self.commit("5.5.4.70632", "Interface/AddOns", "return 2\n")
        with patch.object(ui, "queue_impact", side_effect=OSError("read-only")):
            with self.assertRaises(OSError):
                self.refresh()
        self.assertEqual(self.status()["head"], start)
        self.assertEqual(self.refresh()["previous_head"], start)
        self.assertEqual(len(ui.pending_impacts(self.root, "classic")), 1)

    def test_remote_branch_and_fetch_evidence(self):
        status = self.refresh()
        self.assertEqual(status["version"], "5.5.4.70631")
        self.assertEqual(status["branch"], "classic")
        self.assertEqual(status["remote_branch"], "mists")
        self.assertEqual(status["head"], status["fetch_head"])
        self.assertEqual(status["freshness"], "fresh")
        fetch_head = self.root / ".git/FETCH_HEAD"
        fetch_head.write_text(fetch_head.read_text().replace("branch 'mists'", "branch 'classic'"))
        self.assertEqual(self.status()["freshness"], "invalid")

    def test_relocated_addons_do_not_appear_as_deleted(self):
        start = self.refresh()["head"]
        (self.origin / "Interface/AddOns").rename(self.origin / "AddOns")
        self.commit("5.5.4.70632", "AddOns")
        after = self.refresh()
        self.assertEqual(after["previous_head"], start)
        self.assertEqual(after["addons_path"], "AddOns")
        self.assertEqual(ui.impact(self.root, start, after["head"], {})["files_changed"], 0)
        self.commit("5.5.4.70633", "AddOns", "function SideTabTemplate() end\n")
        latest = self.refresh()
        impact = ui.impact(self.root, after["head"], latest["head"], {"SideTabTemplate": {"Modules/FriendsList.lua"}})
        self.assertEqual(impact["findings"][0]["file"], "AddOns/Blizzard_Test/Test.lua")

    def test_bad_build_and_wrong_ci_origin_are_rejected(self):
        start = self.status()["head"]
        self.commit("Not a build", "Interface/AddOns", "return 2\n")
        with self.assertRaisesRegex(ValueError, "build number"):
            self.refresh()
        self.assertEqual(self.status()["head"], start)
        with self.assertRaisesRegex(SmokeError, "not a BigWigsMods checkout"):
            verify_pin(self.root, {"revision": start, "version": "5.5.4.70631"})
