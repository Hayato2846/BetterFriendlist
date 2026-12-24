"""Regression tests for the standalone Lua benchmark and its archived results."""

import copy
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "bfl_performance.py"
SPEC = importlib.util.spec_from_file_location("bfl_performance", SCRIPT)
perf = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(perf)


class BenchmarkTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        temp = tempfile.TemporaryDirectory(prefix="performance test ", dir=os.environ.get("BFL_TEST_TEMP"))
        cls.addClassCleanup(temp.cleanup)
        cls.root = Path(temp.name)
        cls.abba = cls.root / "paired"
        cls.single = cls.root / "standalone"
        cls.invoke("run", "--baseline", SCRIPT.parents[1], "--output", cls.abba,
                   "--blocks", "1", "--contacts", "17", "--scans", "2")
        cls.invoke("run", "--output", cls.single, "--blocks", "2", "--contacts", "17", "--scans", "2")
        cls.data = perf.read_run(cls.abba)

    @staticmethod
    def invoke(*args, fail=False):
        result = subprocess.run([sys.executable, "-B", SCRIPT, *args], capture_output=True, text=True, timeout=60)
        if bool(result.returncode) != fail:
            raise AssertionError(result.stdout + result.stderr)
        return result.stderr if fail else result.stdout

    def test_stress_boundary(self):
        for size in (600, 601):
            out = self.root / str(size)
            self.invoke("run", "--output", out, "--blocks", "1", "--contacts", str(size), "--scans", "1")
            data = perf.read_run(out)
            self.assertEqual(data["config"]["contacts"], size)
        self.invoke("run", "--output", self.root / "large", "--contacts", "602", fail=True)

    def test_real_modules_and_order(self):
        self.assertEqual(self.data["sources"]["A"]["files"], self.data["sources"]["B"]["files"])
        self.assertEqual([s["label"] for s in self.data["samples"]], list(perf.ABBA) * 2)
        for sample in self.data["samples"]:
            values = sample["values"]
            self.assertEqual(values["first_reads"], 17)
            self.assertEqual(values["warm_reads"], 0)
            self.assertEqual(values["cycle_reads"], 0)
            self.assertEqual(values["cycle_paints"], 100)
            self.assertEqual(values["online"], 17 if sample["scenario"] == "forever" else 14)
        text = (self.abba / "summary.md").read_text(encoding="utf-8")
        self.assertIn("idle_minus_start_kib", text)
        self.assertIn("preliminary", text)

    def test_mirrored_pairing_and_zero_denominator(self):
        data = copy.deepcopy(self.data)
        for sample, value in zip(data["samples"], [10, 11, 40, 45]):
            sample["values"]["first_ms"] = value
        report = perf.render(data)
        self.assertIn("| +1.000 | -5.000 | -2.000 | mixed |", report)
        line = next(s for s in report.splitlines() if s.startswith("| warm_reads "))
        self.assertIn("n/a", line)

    def test_below_resolution_is_not_a_speedup(self):
        data = copy.deepcopy(self.data)
        for sample, value in zip(data["samples"], [1, 0, 0, 1]):
            sample["values"]["warm_ms"] = value
        line = next(s for s in perf.render(data).splitlines() if s.startswith("| warm_ms "))
        self.assertIn("below resolution", line)
        self.assertNotIn("-100.00", line)
        self.assertEqual(line.count("n/a"), 6)

    def test_archives_compare_candidate_only(self):
        text = self.invoke("compare", self.single, self.abba)
        self.assertIn("Historical comparison", text)
        self.assertIn("retail (2 A, 2 B)", text)
        self.assertNotIn("B1-A1", text)
        self.assertIn("distinct runs", self.invoke("compare", self.single, self.single, fail=True))

    def test_mismatched_environment(self):
        folder = self.root / "other"
        folder.mkdir()
        other = perf.read_run(self.single)
        other["config"]["platform"] = "other platform"
        (folder / "results.json").write_text(json.dumps(other), encoding="utf-8")
        self.assertIn("Different workload", self.invoke("compare", folder, self.abba, fail=True))

    def test_reject_partial_corrupt_or_reordered_samples(self):
        folder = self.root / "invalid"
        folder.mkdir()
        for change in (
            lambda data: data["samples"].pop(),
            lambda data: data["samples"].reverse(),
            lambda data: data["samples"][2]["values"].pop("open_kib"),
            lambda data: data["samples"][1]["values"].update(online=0),
            lambda data: data["samples"][1]["values"].update(scan_ms=float("nan")),
            lambda data: data["samples"][1]["values"].update(first_reads=1.5),
            lambda data: data["samples"][1]["values"].update(idle_kib=-1),
        ):
            data = copy.deepcopy(self.data)
            change(data)
            (folder / "results.json").write_text(json.dumps(data), encoding="utf-8")
            with self.assertRaises(ValueError):
                perf.read_run(folder)

    def test_never_overwrite_an_archive(self):
        before = (self.single / "results.json").read_bytes()
        self.assertIn("already exists", self.invoke("run", "--output", self.single, fail=True))
        self.assertEqual(before, (self.single / "results.json").read_bytes())

    def test_failure_does_not_publish_results(self):
        failed = self.root / "failed"
        self.invoke("run", "--repo", self.root, "--output", failed, fail=True)
        self.invoke("run", "--blocks", "0", "--output", failed, fail=True)
        self.invoke("run", "--lua", "missing-lua-interpreter", "--output", failed, fail=True)
        self.assertFalse(failed.exists())

    def test_timeout_and_process_failure_propagate(self):
        with patch.object(subprocess, "run", side_effect=subprocess.TimeoutExpired("lua", 1)):
            with self.assertRaises(subprocess.TimeoutExpired):
                perf.command(["lua"], timeout=1)
        with self.assertRaisesRegex(ValueError, "exited 9"):
            perf.command([sys.executable, "-c", "raise SystemExit(9)"])


if __name__ == "__main__":
    unittest.main()
