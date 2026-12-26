"""Check warning identity and baseline safety through the public entry point."""

import json
import shutil
import unittest

import test_bfl_precommit as fixture


class WarningDelta(unittest.TestCase):
    def setUp(self):
        self.project = fixture.PreCommit()
        self.addCleanup(self.project.doCleanups)
        self.project.setUp()
        self.script = "tools/BFL-PreCommitDelta.ps1"
        self.baseline = self.project.repo / "tools/BFL-PreCommitWarningsBaseline.json"
        self.baseline.parent.mkdir()
        shutil.copyfile(fixture.SOURCE / self.script, self.project.repo / self.script)

    def delta(self, *args, fail=False):
        return self.project.command("pwsh", "-NoProfile", "-File", self.script, *args, fail=fail)

    def test_paths_multiline_context_and_duplicate_occurrences(self):
        first = 'print(\n    "message"\n)\n'
        second = 'print("duplicate")\n'
        self.project.write("One/Test.lua", first)
        self.project.write("Two/Test.lua", second * 2)
        self.delta("-UpdateBaseline")
        original = self.baseline.read_bytes()
        data = json.loads(original)
        self.assertEqual(data["warningCount"], 3)
        self.assertEqual(len({x["Signature"] for x in data["warnings"]}), 3)
        self.project.write("One/Test.lua", "-- shifted\n\n" + first)
        self.assertIn("New warnings:      0", self.delta())
        self.project.write("One/Test.lua", first.replace("message", "changed"))
        self.project.write("Two/Test.lua", second * 3)
        output = self.delta(fail=True)
        self.assertIn("New warnings:      2", output)
        self.assertIn("Resolved warnings: 1", output)
        self.assertIn("One/Test.lua:1", output)
        self.assertIn("Two/Test.lua:3", output)
        self.assertEqual(original, self.baseline.read_bytes())

    def test_legacy_or_failing_checker_cannot_replace_baseline(self):
        old = b'{"warningCount":0,"warnings":[]}'
        self.baseline.write_bytes(old)
        self.assertIn("schema", self.delta(fail=True).lower())
        self.project.write(fixture.LOG, "## [DRAFT]\nUncommitted\n")
        self.assertIn("--sync-changelog", self.delta("-UpdateBaseline", fail=True))
        self.assertEqual(old, self.baseline.read_bytes())


if __name__ == "__main__":
    unittest.main()
