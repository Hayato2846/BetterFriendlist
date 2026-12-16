"""Exercise the mapped source branches and layout changes against local Git fixtures."""

import os
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import bfl_wow_ui as ui
from bfl_smoke import SmokeError, verify_pin


class BigWigsSources(unittest.TestCase):
    def setUp(self):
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
