"""Exercise the mapped source branches and layout changes against local Git fixtures."""

import contextlib
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import bfl_wow_ui as ui
from bfl_smoke import SmokeError, verify_pin


FRIEND_DOC = """local FriendList =
{
    Namespace = "C_FriendList",
    Functions = {
        {
            Name = "GetFriendInfoByIndex",
            Type = "Function",
            Arguments = {
                { Name = "index", Type = "number", Nilable = false },
            },
        },
    },
    Events = {
        {
            Name = "FriendlistUpdate",
            Type = "Event",
            LiteralName = "FRIENDLIST_UPDATE",
        },
    },
}
"""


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

    def refresh(self, force=True):
        return ui.update(self.root, self.status(), 72, force, self.origin.as_posix())

    def publish_friend_doc(self):
        path = self.origin / "Interface/AddOns" / ui.GENERATED / "FriendListDocumentation.lua"
        path.parent.mkdir(parents=True)
        path.write_text(FRIEND_DOC, encoding="utf-8")
        self.commit("5.5.4.70632", "Interface/AddOns")
        self.refresh()
        return path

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
        self.assertEqual(ui.inventory(self.addon)["SideTabTemplate"], {"Local.lua", "Shared.lua"})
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
        evidence = fetch_head.read_text(encoding="utf-8")
        fetch_head.unlink()
        self.assertEqual(self.status()["freshness"], "missing")
        for expected, content in (
            ("empty", ""),
            ("invalid", "abc"),
            ("invalid", evidence.replace("branch 'mists'", "branch 'classic'")),
            ("invalid", evidence.replace(" of ", " of other-")),
            ("invalid", evidence + evidence),
            ("mismatch", evidence.replace(status["head"], "f" * 40)),
            ("fresh", evidence + f"{'e' * 40}\tnot-for-merge\ttag '12' of fixture\n"),
        ):
            with self.subTest(expected=expected, content=content):
                fetch_head.write_text(content, encoding="utf-8")
                self.assertEqual(self.status()["freshness"], expected)
        stamp = fetch_head.stat().st_mtime
        os.utime(fetch_head, (stamp, stamp + 3600))
        self.assertEqual(self.status()["freshness"], "future")
        os.utime(fetch_head, (stamp, stamp - 73 * 3600))
        self.assertEqual(self.status()["freshness"], "stale")
        self.assertEqual(self.refresh(force=False)["result"], "unchanged")

    def test_empty_fetch_updates_and_reports_changed_restrictions(self):
        doc = self.publish_friend_doc()
        (self.root / ".git/FETCH_HEAD").write_text("", encoding="utf-8")
        restricted = FRIEND_DOC.replace("Arguments = {",
                                      'SecretArguments = "AllowedWhenUntainted",\n            Arguments = {')
        doc.write_text(restricted, encoding="utf-8")
        self.commit("5.5.4.70633", "Interface/AddOns")
        after = self.refresh(force=False)
        self.assertEqual(after["result"], "updated")
        self.assertEqual(after["version"], "5.5.4.70633")
        self.assertEqual(after["head"], after["fetch_head"])
        self.assertEqual(self.refresh(force=False)["result"], "cached")
        self.assertEqual(self.refresh()["result"], "unchanged")
        symbol = "C_FriendList.GetFriendInfoByIndex"
        result = ui.impact(self.root, after["previous_head"], after["head"], {symbol: {"Modules/FriendsList.lua"}})
        self.assertEqual([f["symbol"] for f in result["findings"]], [symbol])
        self.assertEqual(result["findings"][0]["change"], "changed")
        self.assertTrue(result["findings"][0]["review_restrictions"])

    def test_renamed_doc_is_ignored_but_new_template_is_reported(self):
        doc = self.publish_friend_doc()
        doc.rename(doc.with_name("NewFriendListDocumentation.lua"))
        (doc.parent.parent / "Tabs.xml").write_text('<Frame name="LargeSideTabButtonTemplate"/>', encoding="utf-8")
        self.commit("5.5.4.70633", "Interface/AddOns")
        after = self.refresh()
        result = ui.impact(self.root, after["previous_head"], after["head"],
                           {"LargeSideTabButtonTemplate": {"BetterFriendlist_Modern.xml"}})
        self.assertEqual([(f["symbol"], f["change"]) for f in result["findings"]],
                         [("LargeSideTabButtonTemplate", "native")])

    def test_dirty_and_wrong_branch_preserved(self):
        previous = self.status()["head"]
        note = self.root / "keep me"
        note.write_text("unchanged", encoding="utf-8")
        self.commit("5.5.4.70632", "Interface/AddOns", "return 2\n")
        with self.assertRaisesRegex(ui.SourceError, "Local changes"):
            self.refresh()
        with self.assertRaisesRegex(ui.SourceError, "Expected mists-ptr, found mists"):
            ui.read_status(self.root, "classic_ptr", 72, self.origin.as_posix())
        self.assertEqual(note.read_text(encoding="utf-8"), "unchanged")
        self.assertEqual(self.status()["head"], previous)

    def test_divergence_is_not_merged(self):
        ui.git(self.root, "-c", "user.name=Local Test", "-c", "user.email=test@example.invalid",
               "-c", "commit.gpgsign=false", "commit", "--allow-empty", "-m", "5.5.4.70632")
        previous = self.status()["head"]
        self.commit("5.5.4.70633", "Interface/AddOns", "return 3\n")
        with self.assertRaisesRegex(ui.SourceError, "cannot fast-forward"):
            self.refresh()
        self.assertEqual(self.status()["head"], previous)
        self.assertFalse(ui.pending_impacts(self.root, "classic"))

    def test_partial_update_reports_failure_and_continues(self):
        args = ["bfl_wow_ui.py", "update", "--branch", "ptr", "--branch", "classic",
                "--references", str(self.base), "--json", "--force-refresh"]
        output = io.StringIO()
        read_status, update = ui.read_status, ui.update
        origin = self.origin.as_posix()
        def local_status(root, branch, age, upstream=origin):
            return read_status(root, branch, age, upstream)

        with patch.object(sys, "argv", args), contextlib.redirect_stdout(output), \
                patch.object(ui, "read_status", local_status), \
                patch.object(ui, "update", side_effect=lambda *a: update(*a, upstream=origin)):
            self.assertEqual(ui.main(), 1)
        result = json.loads(output.getvalue())
        self.assertEqual(result["failed"], 1)
        missing, valid = result["sources"]
        self.assertEqual(missing["branch"], "ptr")
        self.assertIn("Missing or invalid source checkout", missing["error"])
        self.assertEqual((valid["branch"], valid["result"]), ("classic", "unchanged"))

    def test_lookup_is_local_and_namespaced(self):
        self.publish_friend_doc()
        addons = self.status()["addons_path"]
        with patch.object(subprocess, "run", side_effect=AssertionError("unexpected external call")):
            self.assertFalse(ui.lookup(self.root, "C_Other.GetFriendInfoByIndex", addons))
            self.assertEqual(ui.lookup(self.root, "GetFriendInfoByIndex", addons)[0]["symbol"],
                             "C_FriendList.GetFriendInfoByIndex")
            self.assertEqual(ui.lookup(self.root, "FRIENDLIST_UPDATE", addons)[0]["kind"], "Event")
            contract = ui.lookup(self.root, "C_FriendList.GetFriendInfoByIndex", addons)[0]
            self.assertIn('Name = "index"', contract["contract"])

    def test_usage_prefers_definition_over_comments_and_inheritance(self):
        addons = self.status()["addons_path"]
        directory = self.root / addons
        (directory / "A.xml").write_text('<Button inherits="SideTabTemplate"/>', encoding="utf-8")
        (directory / "B.lua").write_text('-- function SideTabTemplate()', encoding="utf-8")
        (directory / "Z.xml").write_text('<Frame name="SideTabTemplate" virtual="true"/>', encoding="utf-8")
        self.assertIn("Z.xml", ui.usages(self.root, "SideTabTemplate", 1, addons)[0])

    def test_stderr_is_not_exit_status(self):
        self.assertEqual(ui.execute([sys.executable, "-c", "import sys; sys.stderr.write('From origin')"],
                                    self.root), "")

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
