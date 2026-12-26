"""Check portable guidance independently of a developer's personal skill copies."""
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import bfl_guidance as guide


class GuidanceTests(unittest.TestCase):
    def test_repo_policy(self):
        self.assertEqual(guide.check(TOOLS.parent), [])

    def test_legacy_defaults_and_missing_references(self):
        with tempfile.TemporaryDirectory() as scratch:
            doc = Path(scratch) / "deployment.md"
            doc.write_text("Use `all` when shared.\n[Reference](missing.md)\nDefault target is Retail:\n")
            errors = guide.inspect(doc)
            self.assertEqual(len(errors), 3, errors)
            doc.write_text("`QA: Package + Deploy All` when packaging changes.\n")
            self.assertEqual(len(guide.inspect(doc)), 1)
            doc.write_text("Use `all` only when explicitly requested.\n[Reference](deployment.md)\n")
            self.assertEqual(guide.inspect(doc), [])

    def test_entrypoint_repository_only(self):
        run = subprocess.run(["pwsh", "-NoProfile", "-File", str(TOOLS / "BFL-WorkflowCheck.ps1"),
                              "-RepositoryOnly", "-Json"], capture_output=True, text=True)
        self.assertEqual(run.returncode, 0, run.stderr + run.stdout)
