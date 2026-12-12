"""Report medians, ranges and paired differences from BFL Memory Probe runs."""

import argparse
import csv
from pathlib import Path
from statistics import median


def load_combined(rows, directory, include_views=False):
    timings, memory = {}, {}
    view_footprint, view_times = {}, {}
    settings, brokers = None, None
    view_order = None
    for kind, field, *data in rows:
        if kind == "startup-config":
            settings = (int(field), int(data[0]))
        elif kind == "brokers":
            brokers = (field, *data)
        elif kind == "timing":
            mark, elapsed = data
            timings.setdefault(int(field), {})[mark] = float(elapsed)
        elif kind == "retained":
            phase, main, broker, _, collected, _, loaded = data
            index = int(field)
            if phase != "settled" or collected != "true" or loaded != "true" or index in memory:
                raise ValueError(f"Invalid post-GC startup checkpoint in {directory}, round {index}")
            memory[index] = (float(main), float(broker))
        elif kind == "views-memory":
            view_footprint[field] = float(data[0])
        elif kind == "views-timing":
            view_times[field] = float(data[0])
        elif kind == "views-order":
            view_order = tuple(field.split(","))
    if not settings or not brokers or settings[0] <= 0 or settings[1] <= 0:
        raise ValueError(f"Missing startup configuration in {directory}")
    rounds = range(1, settings[1] + 1)
    if timings.keys() != set(rounds) or memory.keys() != set(rounds):
        raise ValueError(f"Timing and post-GC memory are required for every startup in {directory}")

    metrics = {}
    for label, first, last in (
        ("Addon load (ms)", "toc-start", "toc-end"),
        ("Main XML (ms)", "toc-main-xml-start", "toc-main-xml-end"),
        ("Style setup (ms)", "style-init-start", "style-init-end"),
        ("Until loading screen ends (ms)", "toc-start", "loading-screen-disabled"),
        ("Until first frame (ms)", "toc-start", "frame-1"),
        ("Until second frame (ms)", "toc-start", "frame-2"),
    ):
        if all(first in timings[index] and last in timings[index] for index in rounds):
            elapsed = [timings[index][last] - timings[index][first] for index in rounds]
            if min(elapsed) < 0:
                raise ValueError(f"Invalid {label} in {directory}")
            metrics[label] = elapsed
    if not {"Addon load (ms)", "Until first frame (ms)", "Until second frame (ms)"} <= metrics.keys():
        raise ValueError(f"Missing required startup timings in {directory}")
    metrics["BetterFriendlist after GC (KiB)"] = [memory[index][0] for index in rounds]
    metrics["Brokers after GC (KiB)"] = [memory[index][1] for index in rounds]
    metrics["BetterFriendlist and brokers after GC (KiB)"] = [sum(memory[index]) for index in rounds]
    if include_views:
        startup = [f"startup{index}" for index in rounds]
        views = ("table", "who", "guild", "raid", "quick_join")
        if view_footprint.keys() != {*startup, "open", "closed"} or view_times.keys() != set(views) or view_order != views:
            raise ValueError(f"Missing view workload checkpoints in {directory}")
        metrics["BFL family at startup after GC (KiB)"] = [view_footprint[phase] for phase in startup]
        for phase in ("open", "closed"):
            metrics[f"BFL family with workload {phase} after GC (KiB)"] = [view_footprint[phase]]
        for view in views:
            metrics[f"First {view} frame (ms)"] = [view_times[view]]
    return metrics, (*settings, *brokers, *(view_order or ()))


def load_run(directory):
    with (directory / "summary.tsv").open(encoding="utf-8-sig", newline="") as file:
        rows = list(csv.reader(file, delimiter="\t"))
    kind, run_id, revision, mode, *environment = rows[0]
    if kind != "run" or len(environment) != 5:
        raise ValueError(f"Missing run header in {directory}")
    if mode in {"StartupCombined", "StartupViews"}:
        metrics, config = load_combined(rows[1:], directory, include_views=mode == "StartupViews")
        return run_id, revision, (mode, *environment, *config), metrics, {}, set()
    metrics, population = {}, {}
    reused_roster_rounds = set()
    for kind, phase, *data in rows[1:]:
        if kind == "sample":
            kib, friends, online, multi, changes, gc = data
            if mode == "GC" and gc != "true":
                raise ValueError(f"Forced collection failed in {directory}/{phase}")
            metrics[f"{phase} (KiB)"] = float(kib)
            population[phase] = (friends, online, multi, changes)
        elif kind == "round":
            labels = ("first frame (ms)", "settled (ms)", "roster complete (ms)", "sampled peak (KiB)")
            for label, value in zip(labels, data[:len(labels)], strict=True):
                if value:
                    metrics[f"Round {phase} {label}"] = float(value)
            if len(data) > len(labels) and data[len(labels)] == "true" and not data[2]:
                reused_roster_rounds.add(f"Round {phase} roster complete (ms)")
    if mode in {"Clean", "GC", "Peak"}:
        if set(population) != {"startup", "open1", "closed1", "open2", "closed2"}:
            raise ValueError(f"Missing memory checkpoints in {directory}")
        metrics["Closed round 2 minus round 1 (KiB)"] = metrics["closed2 (KiB)"] - metrics["closed1 (KiB)"]
    return run_id, revision, (mode, *environment), {key: [value] for key, value in metrics.items()}, population, reused_roster_rounds


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", nargs="+", required=True, type=Path)
    parser.add_argument("--candidate", nargs="+", required=True, type=Path)
    args = parser.parse_args()
    if len(args.baseline) != len(args.candidate):
        parser.error("Provide the same number of reference and candidate runs in paired order")
    baseline = [load_run(path) for path in args.baseline]
    candidate = [load_run(path) for path in args.candidate]
    all_runs = baseline + candidate
    if len({run[0] for run in all_runs}) != len(all_runs):
        parser.error("Each measurement must have a distinct run ID")
    if len({run[2] for run in all_runs}) != 1:
        parser.error("Runs differ in mode, scenario, client, locale, style, theme or startup configuration")
    if len({run[1] for run in baseline}) != 1 or len({run[1] for run in candidate}) != 1:
        parser.error("Each side must use one build revision")
    observed_metrics = set().union(*(run[3] for run in all_runs))
    if any(observed_metrics - run[3].keys() - run[5] for run in all_runs):
        parser.error("Runs have different measurement points")

    pair_count = len(baseline)
    if baseline[0][2][0] in {"StartupCombined", "StartupViews"}:
        pair_count *= len(baseline[0][3]["Addon load (ms)"])
    print(f"{baseline[0][1]} vs {candidate[0][1]} | {pair_count} matched pairs")
    for index, (ref, change) in enumerate(zip(baseline, candidate, strict=True), start=1):
        if ref[4] != change[4]:
            print(f"Pair {index} differs in friend counts or event activity. Check comparability before accepting it.")
    if pair_count < 3:
        print("Fewer than three pairs. Preliminary results.")
    if any(run[5] for run in all_runs):
        print("Scan timings are only compared for rounds that scanned in every run.")
    for metric in baseline[0][3]:
        if any(metric not in run[3] for run in all_runs):
            continue
        ref = [value for run in baseline for value in run[3][metric]]
        change = [value for run in candidate for value in run[3][metric]]
        deltas = [b - a for a, b in zip(ref, change, strict=True)]
        if baseline[0][2][0] == "StartupViews" and len(ref) < pair_count:
            metric += f" ({len(ref)} workload pairs)"
        print(
            f"{metric}\t{median(ref):.2f} [{min(ref):.2f}–{max(ref):.2f}]\t"
            f"{median(change):.2f} [{min(change):.2f}–{max(change):.2f}]\t"
            f"{median(deltas):+.2f} paired median"
        )


if __name__ == "__main__":
    main()
