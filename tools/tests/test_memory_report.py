"""Exercise the WoW probe TSV reader and CLI without a live client."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


REPORT = Path(__file__).resolve().parents[1] / "BFL-MemoryReport.py"


class MemoryReportTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="bfl report ", dir=os.environ.get("BFL_TEST_TEMP"))
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.output = self.root / "result.json"

    def run_report(self, *args, valid=True):
        result = subprocess.run(
            [sys.executable, "-B", "-X", "utf8", REPORT, *args],
            capture_output=True, encoding="utf-8", timeout=15,
        )
        self.assertNotIn("Traceback", result.stderr)
        self.assertEqual(result.returncode, 0 if valid else 2, result.stderr)
        return result.stdout if valid else result.stderr

    def export(self, key, kib=100, *, revision=None, first=1, mode="GC", extra="", replace=None):
        directory = self.root / key
        directory.mkdir()
        rows = [f"run\t{key}\t{revision or key[0]}\t{mode}\tFriends\t71586\tenUS\tmodern\tblizzard"]
        if mode == "StartupWindow":
            rows += ["startup-config\t10\t2", "broker-layout\tintegrated", "brokers\tfalse\tfalse\tfalse"]
            for i in [1, 2]:
                rows.append(f"retained\t{i}\tsettled\t{kib}\t\t4000\ttrue\ttrue\ttrue")
                for mark, value in [("toc-start", 0), ("toc-end", 2*i), ("frame-1", 10), ("frame-2", 12)]:
                    rows.append(f"timing\t{i}\t{mark}\t{value}")
                rows.append(f"sample\tstartup{i}\t{kib}\t\t\t\t\ttrue")
        else:
            rows.append(f"sample\tstartup\t{kib}\t10\t4\t\t0\ttrue")
        for i in [1, 2]:
            rows += [f"sample\topen{i}\t200\t10\t4\t0\t1\ttrue",
                     f"sample\tclosed{i}\t150\t10\t4\t\t2\ttrue",
                     f"round\t{i}\t{first}\t15\t\t\ttrue\t0"]
        body = "\n".join(rows) + "\n" + extra
        if replace:
            self.assertIn(replace[0], body)
            body = body.replace(*replace)
        (directory / "summary.tsv").write_text(body, encoding="utf-8-sig")
        return directory

    def test_explicit_abba_uses_mirrored_blocks_and_unrounded_a_denominators(self):
        inputs = [self.export("A1", 100, first=0), self.export("B1", 95.125),
                  self.export("B2", 252), self.export("A2", 200)]
        out = self.run_report("--abba", *inputs, "--json", self.output)
        result = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertIn("uncertain", out)
        self.assertIn("n/a", out)
        metric = result["metrics"]["startup (KiB)"]
        self.assertEqual(metric["B1-A1"], {"delta": -4.875, "percent": -4.875})
        self.assertEqual(metric["B2-A2"], {"delta": 52, "percent": 26})
        self.assertTrue(metric["sign_change"])
        self.assertIsNone(result["metrics"]["Round 1 first frame (ms)"]["B1-A1"]["percent"])
        self.assertEqual(result["runs"]["A2"]["id"], "A2")

    def test_single_does_not_invent_another_variant_or_overwrite_exports(self):
        baseline = self.export("A1")
        self.run_report("--single", baseline, "--json", self.output)
        data = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertEqual(data["mode"], "single")
        self.assertEqual(data["metrics"]["startup (KiB)"], {"A": 100})
        for path in (self.output, baseline / "summary.tsv"):
            original = path.read_bytes()
            self.run_report("--single", baseline, "--json", path, valid=False)
            self.assertEqual(original, path.read_bytes())

    def test_original_cli_and_population_warning(self):
        a = self.export("A")
        b = self.export("B", 80, replace=("\t10\t4\t", "\t10\t3\t"))
        text = self.run_report("--baseline", a, "--candidate", b)
        self.assertIn("-20.00 paired median", text)
        self.assertIn("friend counts", text)
        self.run_report("--baseline", a, valid=False)
        self.run_report("--single", a, "--candidate", b, valid=False)

    def test_open_event_counts_are_compared_and_old_rounds_remain_valid(self):
        for mode in ("GC", "StartupWindow"):
            with self.subTest(mode=mode):
                a, b = [self.export(mode + str(n), mode=mode, replace=("\ttrue\t0\n", f"\ttrue\t{n}\n"))
                        for n in (1, 4)]
                path = self.root / (mode + ".json")
                text = self.run_report("--baseline", a, "--candidate", b, "--json", path)
                self.assertIn("event activity", text)
                runs = json.loads(path.read_text(encoding="utf-8"))["runs"]
                for key, n in (("A1", 1), ("B1", 4)):
                    self.assertEqual(runs[key]["population"]["rosterEventsAtOpen"], {"1": n, "2": n})
        for i, suffix in enumerate(["", "\ttrue", "\ttrue\t"]):
            legacy = self.export(f"legacy{i}", replace=("\ttrue\t0\n", suffix + "\n"))
            self.run_report("--single", legacy)

    def test_trace_rounds_and_reject_unknown_modes(self):
        for mode in ("First", "Warm", "GCx"):
            path = self.export(mode, mode=mode)
            file = path / "summary.tsv"
            header = file.read_text(encoding="utf-8-sig").splitlines()[0] + "\n"
            sample = "sample\tstartup\t150\t10\t4\t0\t0\tfalse\n"
            file.write_text(header + sample, encoding="utf-8")
            error = self.run_report("--single", path, valid=False)
            if mode == "GCx":
                self.assertIn("Unknown probe mode GCx", error)
                continue
            rounds = "round\t1\t3\t5\t\t\tfalse\t1\n"
            second = "round\t2\t2\t4\t\t\ttrue\t2\n"
            valid = rounds if mode == "First" else rounds + second
            file.write_text(header + valid, encoding="utf-8")
            self.assertIn("Round 1 first frame", self.run_report("--single", path))
            for invalid in [second, rounds + second if mode == "First" else rounds, valid + sample]:
                file.write_text(header + invalid, encoding="utf-8")
                self.run_report("--single", path, valid=False)

    def test_peak_requires_a_positive_peak_in_both_rounds(self):
        path = self.export("peak", mode="Peak", replace=("15\t\t\ttrue", "15\t\t260\ttrue"))
        self.assertIn("Round 2 sampled peak", self.run_report("--single", path))
        file = path / "summary.tsv"
        body = file.read_text(encoding="utf-8-sig")
        for i, value in [(1, ""), (2, "0")]:
            prefix = f"round\t{i}\t1\t15\t\t"
            file.write_text(body.replace(prefix + "260", prefix + value), encoding="utf-8")
            self.run_report("--single", path, valid=False)

    def test_reject_mixed_builds_duplicates_and_settings(self):
        a1, b1, b2, a2 = (self.export(label) for label in ("A1", "B1", "B2", "A2"))
        self.run_report("--abba", a1, b1, b1, a2, valid=False)
        for directory in (self.export("A3", revision="different"),
                          self.export("A4", replace=("modern", "table")),
                          self.export("A5", replace=("71586", "71601"))):
            self.run_report("--abba", a1, b1, b2, directory, valid=False)

    def test_bad_values_duplicates_and_truncation(self):
        for i, patch in enumerate([("startup\t100", "startup\tnan"), ("round\t1\t1", "round\t1\tinf"),
                                   ("\ttrue\t0\n", "\ttrue\t1.5\n"),
                                   ("open1", "open2"), ("round\t2", "round\t1"), ("round\t2", "missing\t2"),
                                   ("closed2", "other"), ("\t10\t4", "\t3\t4"), ("\ttrue\n", "\tfalse\n")]):
            with self.subTest(patch=patch):
                self.run_report("--single", self.export(f"A{i}", replace=patch), "--json", self.output, valid=False)
                self.assertFalse(self.output.exists())
        empty = self.root / "empty"
        empty.mkdir()
        (empty / "summary.tsv").write_bytes(b"")
        self.run_report("--single", empty, valid=False)

    def test_preserve_legacy_views_timing_and_verify_startup_flags(self):
        path = self.export("VW", mode="StartupWindow")
        summary = path / "summary.tsv"
        rows = summary.read_text(encoding="utf-8-sig").splitlines()
        views = ["table", "who", "guild", "raid", "quick_join"]
        rows = [r.replace("StartupWindow", "StartupViews") for r in rows if not r.startswith(("sample", "round"))]
        rows += ["views-order\t" + ",".join(views)]
        rows += [f"views-memory\t{phase}\t200" for phase in ("startup1", "startup2", "open", "closed")]
        rows += [f"views-timing\t{v}\t5\tMissing first-frame time for {v}" for v in views]
        summary.write_text("\n".join(rows), encoding="utf-8")
        self.assertIn("First table frame (ms)", self.run_report("--single", path))
        a = self.export("A", extra="brokers\ttrue\ttrue\ttrue\n")
        b = self.export("B", extra="brokers\tfalse\ttrue\ttrue\n")
        self.run_report("--baseline", a, "--candidate", b, valid=False)

    def startup_export(self, mode, rows, valid=True):
        header = f"run\tA1\tA\t{mode}\tFriends\t71586\tenUS\tmodern\tblizzard\nbrokers\ttrue\ttrue\ttrue\n"
        (self.root / "summary.tsv").write_text(header + "\n".join(rows), encoding="utf-8")
        if not valid:
            self.run_report("--single", self.root, valid=False)
            return
        self.run_report("--single", self.root, "--json", self.output)
        return json.loads(self.output.read_text(encoding="utf-8"))

    def test_standalone_startup_timing(self):
        rows = [f"timing\t{i}\t{mark}\t{value}" for i in (1, 2)
                for mark, value in [("toc-start", 1), ("toc-end", 1 + 2*i), ("frame-1", 10), ("frame-2", 12)]]
        metrics = self.startup_export("StartupTiming", rows)["metrics"]
        self.assertEqual(metrics["Main TOC (ms)"]["A"], 3)
        self.assertFalse(any("KiB" in key for key in metrics))
        self.startup_export("StartupTiming", rows[4:], valid=False)

    def test_standalone_startup_retained_uses_only_settled_memory(self):
        rows = [row for i in (1, 2) for row in (f"retained\t{i}\ttoc-start\t1\t0\t1000\ttrue\ttrue\tfalse",
                                                f"retained\t{i}\tsettled\t{100*i}\t10\t2000\ttrue\ttrue\ttrue")]
        metrics = self.startup_export("StartupRetained", rows)["metrics"]
        self.assertEqual(metrics["BetterFriendlist including brokers after GC (KiB)"]["A"], 160)
        self.assertNotIn("Main TOC (ms)", metrics)
        self.startup_export("StartupRetained", rows[:-1], valid=False)
        self.startup_export("StartupRetained", rows[:-1] + [rows[-1].replace("2000\ttrue", "2000\tfalse")], valid=False)

    def test_legacy_profile_floor_warns_and_requires_all_samples(self):
        phases = ("toc-end", "profile-applied", "database-ready", "modules-ready", "settled")
        rows = [f"sample\t{phase}\t100\t\t\t\t\ttrue" for phase in phases]
        data = self.startup_export("ProfileFloor", rows)
        self.assertTrue(data["warnings"])
        self.assertEqual(set(data["metrics"]), {f"{phase} (KiB)" for phase in phases})
        self.startup_export("ProfileFloor", rows[:-1], valid=False)

    def test_retained_family_totals_stay_separate(self):
        rows = [row for i in (1, 2) for row in (f"retained\t{i}\tsettled\t100\t10\t2000\ttrue\ttrue\ttrue",
                                                f"sample\tstartup-total-{i}\t200\t10\t2\t\t0\t")]
        metrics = self.startup_export("StartupRetained", rows)["metrics"]
        self.assertEqual(metrics["BetterFriendlist including brokers after GC (KiB)"]["A"], 110)
        self.assertEqual(metrics["startup-total-2 (KiB)"]["A"], 200)
        self.startup_export("StartupRetained", rows[:-1], valid=False)

    def test_combined_startup_repeats_are_not_extra_window_measurements(self):
        abba = [self.export(key, mode="StartupWindow") for key in ("A1", "B1", "B2", "A2")]
        text = self.run_report("--abba", *abba, "--json", self.output)
        self.assertIn("2 workload pairs", text)
        report = json.loads(self.output.read_text(encoding="utf-8"))
        self.assertEqual(report["metrics"]["Main TOC (ms)"]["A"], 3)
        self.assertEqual(report["runs"]["B2"]["values"]["open1 (KiB)"], [200])
        for i, extra in enumerate(["timing\t1\ttoc-end\t1\n", "startup-config\t10\t2\n",
                                   "timing\t1\tbad\t-inf\n"]):
            self.run_report("--single", self.export(f"C{i}", mode="StartupWindow", extra=extra), valid=False)
        other = self.export("C4", mode="StartupWindow", replace=("brokers\tfalse", "brokers\ttrue"))
        self.run_report("--baseline", abba[0], "--candidate", other, valid=False)


if __name__ == "__main__":
    unittest.main()
