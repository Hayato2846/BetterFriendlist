"""Repeatable offline BetterFriendlist benchmarks. No WoW installation or live data required."""

import argparse
import hashlib
import json
import math
import os
import platform
import statistics
import subprocess
import sys
import tempfile
import uuid
from datetime import datetime, timezone
from pathlib import Path, PurePosixPath


TOOLS = Path(__file__).resolve().parent
HARNESS = ("BFL-PerformanceSmoke.lua", "BFL-FriendsListStartupSmoke.lua")
SCENARIOS = ("retail", "forever")
COUNTS = ("first_reads", "warm_reads", "scan_reads", "first_paints", "warm_paints",
          "cycle_reads", "cycle_paints")
METRICS = ("start_kib", "open_kib", "warm_kib", "idle_kib",
           "start_ms", "first_ms", "warm_ms", "warm_cycle_ms", "scan_ms", *COUNTS)
FIELDS = ("contacts", "online", "scans", *METRICS)
ABBA = ("A1", "B1", "B2", "A2")
SCHEMA = "bfl-offline-v1"


def check(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def command(args, timeout=30):
    proc = subprocess.run(args, capture_output=True, timeout=timeout)
    if proc.returncode:
        reason = (proc.stderr or proc.stdout).decode("utf-8", "replace")
        raise ValueError(f"{args[0]} exited {proc.returncode}: {reason.strip()}")
    return proc


def validate(values, scenario, contacts, scans):
    check(set(values) == set(FIELDS), "Missing or unexpected benchmark metric")
    for key, value in values.items():
        check(type(value) in (float, int) and math.isfinite(value) and value >= 0, f"Invalid {key}")
        if key in COUNTS or key in ("contacts", "online", "scans"):
            check(int(value) == value, f"Non-integral {key}")
    online = contacts if scenario == "forever" else contacts - contacts // 5
    check((values["contacts"], values["online"], values["scans"]) == (contacts, online, scans),
          "Unexpected benchmark population or scan count")


def measure(lua, harness, source, scenario, contacts, scans, timeout):
    result = command([lua, "-E", str(harness), str(source), "--benchmark",
                      scenario, str(contacts), str(scans), "--inputs"], timeout)
    fields = result.stdout.decode().strip().split("\t")
    check(len(fields) == len(FIELDS), "Unexpected benchmark output")
    values = {}
    for field in fields:
        key, value = field.split("=", 1)
        values[key] = float(value)
    validate(values, scenario, contacts, scans)
    inputs = set(result.stderr.decode().splitlines())
    check("Modules/FriendsList.lua" in inputs, "Missing production input list")
    for path in inputs:
        p = PurePosixPath(path)
        check(path.endswith(".lua") and not p.is_absolute() and ".." not in p.parts
              and p.as_posix() == path and "\\" not in path and ":" not in path,
              f"Unexpected benchmark input: {path!r}")
    return values, inputs


def snapshot(root, destination, inputs, ref=None):
    """Pin only the production inputs. Both variants use the exact same test harness."""
    def git(*args):
        return command(["git", "-C", str(root), *args]).stdout

    if ref:
        revision = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode().strip()
    elif (root / ".git").exists():
        revision = git("rev-parse", "HEAD").decode().strip()
    else:
        revision = None
    files = {}
    for name in sorted(inputs):
        raw = git("show", revision + ":" + name) if ref else (root / name).read_bytes()
        normalized = raw.replace(b"\r\n", b"\n")
        files[name] = digest(normalized)
        path = destination / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(normalized)
    if not ref:
        for name, signature in files.items():
            check(digest((root / name).read_bytes().replace(b"\r\n", b"\n")) == signature,
                  f"Input changed during capture: {name}")
    return {"revision": revision, "source": "commit" if ref else "files", "files": files}


def run(args):
    check(not args.output.exists(), f"Output already exists: {args.output}")
    check(1 <= args.contacts <= 500 and 1 <= args.scans <= 1000 and 1 <= args.blocks <= 100,
          "Expected 1..500 contacts, 1..1000 scans and 1..100 blocks")
    check(1 <= args.timeout <= 600, "Expected timeout in 1..600 seconds")
    version = command([args.lua, "-v"])
    lua_version = (version.stdout + version.stderr).decode().strip()
    check(lua_version.startswith("Lua 5.4."), "Lua 5.4 is required")
    scenarios = list(SCENARIOS) if args.scenario == "both" else [args.scenario]
    config = {"lua": lua_version, "platform": platform.platform(), "contacts": args.contacts,
              "scans": args.scans, "scenarios": scenarios, "harness": {}}
    result = {"schema": SCHEMA, "id": uuid.uuid4().hex, "created": datetime.now(timezone.utc).isoformat(),
              "config": config, "blocks": args.blocks, "sources": {}, "samples": []}
    with tempfile.TemporaryDirectory(prefix="bfl-perf-") as directory:
        folder = Path(directory)
        for name in HARNESS:
            raw = (TOOLS / name).read_bytes().replace(b"\r\n", b"\n")
            config["harness"][name] = digest(raw)
            (folder / name).write_bytes(raw)
        harness = folder / HARNESS[0]
        # Discover the fixture's dependencies once, outside the measured sequence.
        _, inputs = measure(args.lua, harness, args.repo, scenarios[0], args.contacts, 1, args.timeout)
        sources = result["sources"]
        if args.baseline or args.baseline_ref:
            sources["A"] = snapshot(args.baseline or args.repo, folder / "A", inputs, args.baseline_ref)
        sources["B"] = snapshot(args.repo, folder / "B", inputs)
        for scenario in scenarios:
            for block in range(1, args.blocks + 1):
                for label in ABBA if "A" in sources else ("B",):
                    values, used = measure(args.lua, harness, folder / label[0], scenario,
                                           args.contacts, args.scans, args.timeout)
                    check(used == inputs, "Loaded input set changed during comparison")
                    result["samples"].append({"scenario": scenario, "block": block,
                                              "label": label, "values": values})
    report = render(result)
    args.output.mkdir(parents=True)
    (args.output / "summary.md").write_text(report, encoding="utf-8")
    (args.output / "results.json").write_text(json.dumps(result, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    print(f"{len(result['samples'])} offline samples. Report: {args.output / 'summary.md'}")


def read_run(folder):
    run = json.loads((folder / "results.json").read_text(encoding="utf-8"))
    check(run["schema"] == SCHEMA and run["id"], "Invalid offline benchmark archive")
    config = run["config"]
    check(config["scenarios"] in (["retail"], ["forever"], list(SCENARIOS)), "Invalid scenarios")
    check(1 <= run["blocks"] <= 100 and set(run["sources"]) in ({"B"}, {"A", "B"}), "Invalid series")
    check(1 <= config["contacts"] <= 500 and 1 <= config["scans"] <= 1000, "Invalid workload")
    check(set(config["harness"]) == set(HARNESS) and config["platform"] and config["lua"], "Missing context")
    for source in run["sources"].values():
        check("Modules/FriendsList.lua" in source["files"] and source["source"] in ("commit", "files"),
              "Missing source identity")
    labels = ABBA if "A" in run["sources"] else ("B",)
    expected = [(s, i, label) for s in config["scenarios"]
                for i in range(1, run["blocks"] + 1) for label in labels]
    actual = [(s["scenario"], s["block"], s["label"]) for s in run["samples"]]
    check(expected == actual, "Incomplete or out-of-order series")
    for sample in run["samples"]:
        validate(sample["values"], sample["scenario"], config["contacts"], config["scans"])
    return run


def describe(series, timed=False):
    def show(value):
        return "below resolution" if timed and not value else f"{value:.3f}"
    return f"{show(statistics.median(series))} [{show(min(series))}, {show(max(series))}]"


def render(run, history=None):
    config = run["config"]
    paired = history is None and "A" in run["sources"]
    lines = ["# BetterFriendlist offline benchmark", "",
             "Modern, synthetic accounts, mocked WoW APIs. Lua heap after GC and os.clock times include fixture work.",
             "These are not in-game measurements. Absolute samples show median [min, max].",
             "A zero clock interval means below resolution. Such rows omit time comparisons.",
             "warm_cycle_ms averages 100 close, timer and reopen cycles. Cycle counts cover the full batch.",
             "Reads count GetFriendAccountInfo calls only. Paints count data provider publications.", "",
             f"{config['contacts']} contacts, {config['scans']} unchanged scans per sample. {config['lua']}", ""]

    def identify(label, data, side):
        info = data["sources"][side]
        signature = digest(json.dumps(info["files"], sort_keys=True).encode())
        lines.append(f"- {label} {info['source']} {info['revision'] or 'unversioned'}, inputs {signature[:12]}, run {data['id']}")

    if history:
        identify("A", history, "B")
        lines.append("  Historical comparison of the two candidate series. No time pairing.")
    elif paired:
        identify("A", run, "A")
        lines.append("  A1, B1, B2, A2. Paired columns show medians of individual differences.")
        if run["blocks"] == 1:
            lines.append("  Only two pairs. Treat as preliminary.")
    identify("B", run, "B")
    lines += ["", "Delta is the difference of medians. Percent uses the A median. Timing and heap changes are advisory."]

    for scenario in config["scenarios"]:
        def select(data, side):
            return [s["values"] for s in data["samples"] if s["scenario"] == scenario and s["label"][0] == side]
        a = select(history, "B") if history else select(run, "A")
        b = select(run, "B")
        lines += ["", f"## {scenario} ({len(a)} A, {len(b)} B)", ""]
        header = ["Metric", "B"]
        if a:
            header = ["Metric", "A", "B", "Delta", "%"]
        if paired:
            header += ["B1-A1", "B2-A2", "Paired delta", "Direction"]
        lines += ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
        for metric in (*METRICS, "open_minus_start_kib", "idle_minus_start_kib"):
            def value(x):
                if metric.endswith("_minus_start_kib"):
                    return x[metric.split("_")[0] + "_kib"] - x["start_kib"]
                return x[metric]
            av = [value(x) for x in a]
            bv = [value(x) for x in b]
            timed = metric.endswith("_ms")
            cells = [metric, describe(bv, timed)]
            if a:
                cells = [metric, describe(av, timed), describe(bv, timed)]
                if timed and (0 in av or 0 in bv):
                    cells += ["n/a"] * (len(header) - len(cells))
                    lines.append("| " + " | ".join(cells) + " |")
                    continue
                base = statistics.median(av)
                delta = statistics.median(bv) - base
                cells += [f"{delta:+.3f}", f"{100 * delta / base:+.2f}" if base > 0 else "n/a"]
            if paired:
                diffs = [y - x for x, y in zip(av, bv, strict=True)]
                if min(diffs) > 0 or max(diffs) < 0:
                    direction = "one-sided"
                else:
                    direction = "mixed" if any(diffs) else "flat"
                cells += [f"{statistics.median(d):+.3f}" for d in (diffs[::2], diffs[1::2], diffs)]
                cells.append(direction)
            lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    actions = parser.add_subparsers(dest="action", required=True)
    bench = actions.add_parser("run", help="Record a standalone baseline or paired A-B-B-A blocks")
    bench.add_argument("--repo", type=Path, default=TOOLS.parent, help="Candidate B")
    source = bench.add_mutually_exclusive_group()
    source.add_argument("--baseline", type=Path, help="Source directory for A")
    source.add_argument("--baseline-ref", help="Local Git revision for A in --repo")
    bench.add_argument("--scenario", choices=(*SCENARIOS, "both"), default="both")
    bench.add_argument("--contacts", type=int, default=100)
    bench.add_argument("--scans", type=int, default=25)
    bench.add_argument("--blocks", type=int, default=3)
    bench.add_argument("--lua", default=os.environ.get("BFL_LUA", "lua"))
    bench.add_argument("--timeout", type=int, default=60, help="Seconds per Lua process")
    bench.add_argument("--output", type=Path, required=True, help="New directory for results.json and summary.md")
    compare = actions.add_parser("compare", help="Compare candidate samples from two existing archives")
    compare.add_argument("baseline", type=Path)
    compare.add_argument("candidate", type=Path)
    args = parser.parse_args()
    try:
        if args.action == "run":
            run(args)
        else:
            a, b = read_run(args.baseline), read_run(args.candidate)
            check(a["id"] != b["id"], "Expected distinct runs")
            check(a["config"] == b["config"], "Different workload, interpreter, platform or harness")
            print(render(b, a), end="")
    except (OSError, ValueError, TypeError, KeyError, OverflowError, subprocess.TimeoutExpired) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
