"""Report medians, ranges and paired differences from BFL Memory Probe runs."""

import argparse
import csv
import json
from math import isfinite
from pathlib import Path
from statistics import median


COMBINED_MODES = {"StartupCombined", "StartupViews", "StartupWindow"}
STARTUP_MODES = COMBINED_MODES | {"StartupTiming", "StartupRetained"}
WINDOW_MODES = {"Clean", "GC", "Peak", "First", "Warm", "StartupWindow"}
# Historical, one-off BFL probes also emitted standard post-GC sample rows.
# Check the observed count and endpoints before reading those rows.
LEGACY_SAMPLES = {
    "ProfileFloor": (5, "toc-end", "settled"),
    "ProfileFloorTOC": (5, "toc-end", "settled"),
    "GuildReopen": (6, "startup", "guild-reclosed"),
    "GuildRetained": (4, "startup", "guild-closed"),
    "WindowRetained": (4, "startup", "main-closed"),
    "InteractionsFirstUse": (8, "startup-closed", "all-closed"),
    "RosterSpareRelease": (7, "startup", "without-spare-index"),
    "RosterRetainedTimeline": (16, "early-close/startup", "hold-open/without-published-roster"),
    "MainRetainedBreakdown": (12, "shell/startup", "full/closed"),
    "RAFRetainedSplit": (20, "direct/startup", "after-friends/without-published-roster"),
}
PROBE_MODES = STARTUP_MODES | WINDOW_MODES | {"Startup", "StartupClean"} | set(LEGACY_SAMPLES)
MAIN_MEMORY = "BetterFriendlist main folder after GC (KiB)"
BROKER_MEMORY = "Separate broker companion after GC (KiB)"


def load_startup(rows, directory, mode):
    timings, memory = {}, {}
    view_footprint, view_times = {}, {}
    settings, brokers, layout = None, None, None
    view_order = None
    for kind, field, *data in rows:
        if kind == "startup-config":
            settings = (int(field), int(data[0]))
        elif kind == "brokers":
            if brokers or len(data) != 2 or not {field, *data} <= {"true", "false"}:
                raise ValueError(f"Invalid broker settings in {directory}")
            brokers = (field, *data)
        elif kind == "broker-layout":
            if layout or data or field not in {"companion", "integrated"}:
                raise ValueError(f"Invalid broker layout in {directory}")
            layout = field
        elif kind == "timing":
            mark, elapsed = data
            timings.setdefault(int(field), {})[mark] = float(elapsed)
        elif kind == "retained":
            phase, main, broker, _, collected, _, loaded = data
            index = int(field)
            if mode == "StartupRetained" and phase != "settled":
                continue  # Intermediate marks include partially loaded addons.
            if phase != "settled" or collected != "true" or loaded != "true" or index in memory:
                raise ValueError(f"Invalid post-GC startup checkpoint in {directory}, round {index}")
            memory[index] = (float(main), float(broker or 0))
        elif kind == "views-memory":
            view_footprint[field] = float(data[0])
        elif kind == "views-timing":
            view_times[field] = float(data[0])
        elif kind == "views-order":
            view_order = tuple(field.split(","))
    if mode not in COMBINED_MODES:
        # Older single-purpose probes do not export startup-config.
        indices = {int(row[1]) for row in rows if row[0] in {"timing", "retained"}}
        settings = (None, len(indices))
    if not settings or not brokers or (settings[0] is not None and settings[0] <= 0) or settings[1] <= 0:
        raise ValueError(f"Missing startup configuration in {directory}")
    if settings[1] > len(rows):
        raise ValueError(f"Missing startup rounds in {directory}")
    rounds = range(1, settings[1] + 1)
    if timings.keys() != (set() if mode == "StartupRetained" else set(rounds)):
        raise ValueError(f"Invalid startup timing rounds in {directory}")
    if memory.keys() != (set() if mode == "StartupTiming" else set(rounds)):
        raise ValueError(f"Invalid post-GC startup rounds in {directory}")

    if any(row.keys() != timings[1].keys() for row in timings.values()):
        raise ValueError(f"Different timing marks across startup repetitions in {directory}")

    # Older exports used a separate companion. Never infer integration from missing memory.
    layout = layout or "companion"
    friends, guild, loaded = brokers
    if (loaded == "true") != (layout == "companion" and "true" in (friends, guild)):
        raise ValueError(f"Broker load state conflicts with layout or settings in {directory}")
    for index, (main, broker) in memory.items():
        if not isfinite(main) or main <= 0 or not isfinite(broker) or broker < 0:
            raise ValueError(f"Invalid post-GC memory in {directory}, round {index}")
        if (broker > 0) != (loaded == "true"):
            raise ValueError(f"Broker memory conflicts with load state in {directory}, round {index}")

    metrics = {}
    for label, first, last in (
        ("Addon load (ms)", "toc-start", "toc-end"),
        ("Main TOC through ADDON_LOADED (ms)", "toc-start", "core-init-end"),
        ("ADDON_LOADED handler (ms)", "core-init-start", "core-init-end"),
        ("Module initialization (ms)", "modules-init-start", "modules-init-end"),
        ("PLAYER_LOGIN handler (ms)", "core-login-start", "core-login-end"),
        ("Main XML (ms)", "toc-main-xml-start", "toc-main-xml-end"),
        ("Style setup (ms)", "style-init-start", "style-init-end"),
        ("Until loading screen ends (ms)", "toc-start", "loading-screen-disabled"),
        ("Until first frame (ms)", "toc-start", "frame-1"),
        ("Until second frame (ms)", "toc-start", "frame-2"),
    ):
        if timings and all(first in timings[index] and last in timings[index] for index in rounds):
            elapsed = [timings[index][last] - timings[index][first] for index in rounds]
            if min(elapsed) < 0:
                raise ValueError(f"Invalid {label} in {directory}")
            metrics[label] = elapsed
    if timings and not {"Addon load (ms)", "Until first frame (ms)", "Until second frame (ms)"} <= metrics.keys():
        raise ValueError(f"Missing required startup timings in {directory}")
    if memory:
        metrics[MAIN_MEMORY] = [memory[index][0] for index in rounds]
        metrics[BROKER_MEMORY] = [memory[index][1] for index in rounds]
        metrics["BetterFriendlist including brokers after GC (KiB)"] = [sum(memory[index]) for index in rounds]
    if mode == "StartupViews":
        startup = [f"startup{index}" for index in rounds]
        views = ("table", "who", "guild", "raid", "quick_join")
        if view_footprint.keys() != {*startup, "open", "closed"} or view_times.keys() != set(views) or view_order != views:
            raise ValueError(f"Missing view workload checkpoints in {directory}")
        metrics["BFL family at startup after GC (KiB)"] = [view_footprint[phase] for phase in startup]
        for phase in ("open", "closed"):
            metrics[f"BFL family with workload {phase} after GC (KiB)"] = [view_footprint[phase]]
        for view in views:
            metrics[f"First {view} frame (ms)"] = [view_times[view]]
    return metrics, (*settings, friends, guild, *(view_order or ()), layout)


def validate_rows(rows):
    # Reject duplicate checkpoints before converting them to dictionaries.
    seen = set()
    for kind, field, *data in rows:
        if not kind or not field:
            raise ValueError("Missing row type or checkpoint")
        key = (kind, field)
        if kind in {"timing", "retained", "addon", "views-addon"}:
            key += (data[0],)
        elif kind in {"startup-config", "brokers", "broker-layout", "views-order"}:
            key = (kind,)
        if kind == "run" or key in seen:
            raise ValueError(f"Duplicate row {key}")
        seen.add(key)
        if kind in {"round", "timing", "retained"} and (not field.isdecimal() or str(int(field)) != field):
            raise ValueError(f"Invalid index in {key}")
        if kind == "startup-config" and len(data) != 1:
            raise ValueError("Invalid startup configuration")
        if kind == "brokers" and (len(data) != 2 or not {field, *data} <= {"true", "false"}):
            raise ValueError("Invalid broker flags")
        if kind == "round":
            if len(data) not in (4, 5, 6) or not all(data[:2]) or float(data[1]) < float(data[0]):
                raise ValueError(f"Incomplete or invalid round {field}")
            if len(data) > 4 and data[4] not in {"", "true", "false"}:
                raise ValueError(f"Invalid reuse flag in round {field}")
            if len(data) == 6 and data[5] and not data[5].isdecimal():
                raise ValueError(f"Invalid event count in round {field}")
        # Legacy views-timing records append Lua assert's message after the numeric result.
        values = {
            "timing": data[1:], "retained": data[1:4], "round": data[:4] + data[5:],
            "addon": data[1:2], "views-addon": data[1:2], "sample": data[:5],
            "views-memory": data, "views-timing": data[:1], "social-tab": data[:1], "lod": data,
        }.get(kind, ())
        for cell in values:
            if cell and (not isfinite(float(cell)) or float(cell) < 0):
                raise ValueError(f"Invalid numeric value in {key}")


def load_run(directory):
    with (directory / "summary.tsv").open(encoding="utf-8-sig", newline="") as file:
        rows = list(csv.reader(file, delimiter="\t"))
    if not rows or len(rows[0]) != 9 or rows[0][0] != "run" or not all(cell.strip() for cell in rows[0][:7]):
        raise ValueError(f"Missing run header in {directory}")
    _, run_id, revision, mode, *environment = rows[0]
    if mode == "StartupWindow" and any(row[:1] == ["window"] for row in rows):
        raise ValueError("Custom window traces require their original analyzer, not the standard Memory Probe format")
    validate_rows(rows[1:])
    if mode not in PROBE_MODES:
        raise ValueError(f"Unknown probe mode {mode} in {directory}")
    if mode == "Startup":
        raise ValueError("Startup is a Perfy trace. Use its trace export for analysis.")
    if mode in LEGACY_SAMPLES:
        samples = [row for row in rows if row[0] == "sample"]
        if (not samples or (len(samples), samples[0][1], samples[-1][1]) != LEGACY_SAMPLES[mode]
                or any(row[-1] != "true" for row in samples)):
            raise ValueError(f"Incomplete historical {mode} samples in {directory}")
    elif not all(environment):
        raise ValueError(f"Incomplete run configuration in {directory}")
    if mode in {"StartupCombined", "StartupViews", "StartupTiming"}:
        metrics, config = load_startup(rows[1:], directory, mode)
        return run_id, revision, (mode, *environment, *config), metrics, {}, set()
    if mode in WINDOW_MODES:
        required = {"1"} if mode == "First" else {"1", "2"}
        if {row[1] for row in rows[1:] if row[0] == "round"} != required:
            raise ValueError(f"Missing or unexpected window rounds in {directory}")
    metrics, population, open_events = {}, {}, {}
    reused_roster_rounds = set()
    for kind, phase, *data in rows[1:]:
        if kind == "brokers" and mode not in STARTUP_MODES:
            environment.extend((phase, *data))
        if kind == "sample":
            if mode in {"First", "Warm"}:
                raise ValueError(f"Unexpected sample in {mode} trace in {directory}")
            kib, friends, online, multi, changes, gc = data
            if (mode in {"GC", "StartupWindow"} or phase.endswith("-gc")) and gc != "true":
                raise ValueError(f"Forced collection failed in {directory}/{phase}")
            if float(kib) <= 0 or (friends and online and not 0 <= int(online) <= int(friends)):
                raise ValueError(f"Invalid memory or contact counts in {directory}/{phase}")
            metrics[f"{phase} (KiB)"] = float(kib)
            population[phase] = (friends, online, multi, changes)
        elif kind == "social-tab" and data[0]:
            metrics[f"{phase} ready (ms)"] = float(data[0])
        elif kind == "lod":
            metrics[f"{phase} loader (ms)"] = float(data[0])
        elif kind == "round":
            if mode == "Peak" and (not data[3] or float(data[3]) <= 0):
                raise ValueError(f"Missing or invalid peak in round {phase} in {directory}")
            if len(data) == 6 and data[5]:
                open_events[phase] = int(data[5])
            labels = ("first frame (ms)", "settled (ms)", "roster complete (ms)", "sampled peak (KiB)")
            for label, value in zip(labels, data[:len(labels)], strict=True):
                if value:
                    metrics[f"Round {phase} {label}"] = float(value)
            if len(data) > len(labels) and data[len(labels)] == "true" and not data[2]:
                reused_roster_rounds.add(f"Round {phase} roster complete (ms)")
    if mode == "StartupClean":
        expected = {f"startup{i}{suffix}" for i in range(1, len(population) // 2 + 1) for suffix in ("", "-gc")}
        if not expected or set(population) != expected:
            raise ValueError(f"Missing clean startup samples in {directory}")
    if mode in {"Clean", "GC", "Peak"}:
        if set(population) != {"startup", "open1", "closed1", "open2", "closed2"}:
            raise ValueError(f"Missing memory checkpoints in {directory}")
        metrics["Closed round 2 minus round 1 (KiB)"] = metrics["closed2 (KiB)"] - metrics["closed1 (KiB)"]
    if open_events:
        population["rosterEventsAtOpen"] = open_events
    if mode == "StartupRetained":
        startup, config = load_startup(rows[1:], directory, mode)
        # A previous probe additionally recorded whole-family totals. Keep
        # these separate from the main and broker post-GC measurements.
        totals = {f"startup-total-{i+1}" for i in range(len(startup[MAIN_MEMORY]))}
        if population and population.keys() != totals:
            raise ValueError(f"Incomplete startup totals in {directory}")
        startup.update({key: [value] for key, value in metrics.items()})
        return run_id, revision, (mode, *environment, *config), startup, population, reused_roster_rounds
    if mode == "StartupWindow":
        startup, config = load_startup(rows[1:], directory, mode)
        # The startup loop repeats after reloads. Subsequent clicks run just once.
        phases = [f"startup{i+1}" for i in range(len(startup["Addon load (ms)"]))]
        if not {*phases, "open1", "closed1", "open2", "closed2"} <= population.keys():
            raise ValueError(f"Missing window comparison checkpoint in {directory}")
        startup["BFL family at startup after GC (KiB)"] = [metrics.pop(f"{phase} (KiB)") for phase in phases]
        metrics["Closed round 2 minus round 1 (KiB)"] = metrics["closed2 (KiB)"] - metrics["closed1 (KiB)"]
        times = [value for key, value in metrics.items() if key.endswith(" loader (ms)")]
        if times:
            metrics["Combined companion loaders (ms)"] = sum(times)
        startup.update({key: [value] for key, value in metrics.items()})
        return run_id, revision, (mode, *environment, *config), startup, population, reused_roster_rounds
    return run_id, revision, (mode, *environment), {key: [value] for key, value in metrics.items()}, population, reused_roster_rounds


def describe(values):
    return f"{median(values):.2f} [{min(values):.2f}–{max(values):.2f}]"


def percentage(delta, reference):
    return delta / reference * 100 if reference else None


def format_percent(value):
    return f"{value:+.2f}%" if value is not None else "n/a"


def report(baseline, candidate, abba):
    runs = baseline + candidate
    if len({run[0].casefold() for run in runs}) != len(runs):
        raise ValueError("Each measurement must have a distinct run ID")
    mode = baseline[0][2][0]
    startup = mode in STARTUP_MODES
    # Layout may change between builds, never between repetitions of one build.
    if len({run[2][:-1] if startup else run[2] for run in runs}) != 1:
        raise ValueError("Runs differ in mode, scenario, client, locale, style, theme or startup configuration")
    if any(len({(run[1], run[2]) for run in side}) > 1 for side in (baseline, candidate)):
        raise ValueError("Each side must use one build revision and broker layout")
    observed = set().union(*(run[3] for run in runs))
    if not observed or any(observed - run[3].keys() - run[5] for run in runs):
        raise ValueError("Missing or different measurement points")

    result = {"schemaVersion": 1, "mode": "abba" if abba else "paired" if candidate else "single",
              "runs": {}, "metrics": {}, "warnings": []}
    for side, entries in (("A", baseline), ("B", candidate)):
        for i, (run_id, revision, config, metrics, population, _) in enumerate(entries, start=1):
            if any(not isfinite(value) for values in metrics.values() for value in values):
                raise ValueError(f"Non-finite measurement in {run_id}")
            result["runs"][f"{side}{i}"] = dict(id=run_id, revision=revision, configuration=config,
                                                population=population, values=metrics)
    warnings = result["warnings"]
    if mode in LEGACY_SAMPLES:
        warnings.append("Historical probe. Only standard memory samples are compared. Verify the original workload.")
    if candidate:
        pair_count = len(baseline) * max(map(len, baseline[0][3].values()))
        print(f"{baseline[0][1]} vs {candidate[0][1]} | {pair_count} matched pairs")
        if startup:
            print(f"Broker layout: {baseline[0][2][-1]} vs {candidate[0][2][-1]}")
        for i, (ref, change) in enumerate(zip(baseline, candidate, strict=True), start=1):
            if ref[4] != change[4]:
                warnings.append(f"Pair {i} differs in friend counts or event activity. Check comparability.")
        if abba:
            warnings.append("Two mirrored blocks. Preliminary results. Block percentages use the respective A median.")
        elif pair_count < 3:
            warnings.append("Fewer than three pairs. Preliminary results.")
        if any(run[5] for run in runs):
            warnings.append("Scan timings are only compared for rounds that scanned in every run.")
    else:
        print(f"{baseline[0][1]} | single baseline | {baseline[0][0]}")
    for warning in warnings:
        print(warning)

    for metric in baseline[0][3]:
        # Integrated broker memory cannot be isolated from the main addon.
        if startup and metric in {MAIN_MEMORY, BROKER_MEMORY} and any(run[2][-1] == "integrated" for run in runs):
            continue
        if any(metric not in run[3] for run in runs):
            continue
        ref = [value for run in baseline for value in run[3][metric]]
        label = "Main TOC (ms)" if metric == "Addon load (ms)" else metric
        record = {"A": median(ref)}
        result["metrics"][label] = record
        if not candidate:
            print(f"{label}\t{describe(ref)}")
            continue
        change = [value for run in candidate for value in run[3][metric]]
        deltas = [b - a for a, b in zip(ref, change, strict=True)]
        record.update(B=median(change), paired_median=median(deltas))
        if len(ref) < pair_count:
            label += f" ({len(ref)} workload pairs)"
        line = f"{label}\t{describe(ref)}\t{describe(change)}\t{median(deltas):+.2f} paired median"
        if abba:
            # Startup may have repeats, while both window opens occur just once per directory.
            differences = []
            for i, (a, b) in enumerate(zip(baseline, candidate, strict=True), start=1):
                old = median(a[3][metric])
                delta = median(b[3][metric]) - old
                pct = percentage(delta, old)
                key = f"B{i}-A{i}"
                record[key] = {"delta": delta, "percent": pct}
                line += f"\t{key} {delta:+.2f} ({format_percent(pct)})"
                differences.append(delta)
            record["sign_change"] = min(differences) < 0 < max(differences)
            if record["sign_change"]:
                line += "\tuncertain (opposite directions)"
        print(line)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--baseline", nargs="+", type=Path)
    source.add_argument("--single", type=Path, metavar="DIR", help="Summarize one probe export")
    source.add_argument("--abba", type=Path, nargs=4, metavar=("A1", "B1", "B2", "A2"))
    parser.add_argument("--candidate", nargs="+", type=Path)
    parser.add_argument("--json", type=Path, metavar="NEW_FILE", help="Create a new machine-readable report")
    args = parser.parse_args()
    if args.abba:
        a1, b1, b2, a2 = args.abba
        left, right = [a1, a2], [b1, b2]
    elif args.single:
        left, right = [args.single], []
    else:
        left, right = args.baseline, args.candidate or []
        if len(left) != len(right):
            parser.error("Provide the same number of reference and candidate runs in paired order")
    if args.json and args.json.exists():
        parser.error(f"Refusing to overwrite {args.json}")
    if not args.baseline and args.candidate:
        parser.error("--candidate requires --baseline")
    try:
        result = report([load_run(path) for path in left], [load_run(path) for path in right], bool(args.abba))
        text = json.dumps(result, indent=2, allow_nan=False, ensure_ascii=False)
        if args.json:
            with args.json.open("x", encoding="utf-8") as file:
                file.write(text + "\n")
    except (OSError, ValueError, IndexError, csv.Error, OverflowError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    main()
