"""Report medians, ranges and paired differences from BFL Memory Probe runs."""

import argparse
import csv
from math import isfinite
from pathlib import Path
from statistics import median


COMBINED_MODES = {"StartupCombined", "StartupViews", "StartupWindow"}
MAIN_MEMORY = "BetterFriendlist main folder after GC (KiB)"
BROKER_MEMORY = "Separate broker companion after GC (KiB)"


def load_combined(rows, directory, include_views=False):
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
            if phase != "settled" or collected != "true" or loaded != "true" or index in memory:
                raise ValueError(f"Invalid post-GC startup checkpoint in {directory}, round {index}")
            memory[index] = (float(main), float(broker or 0))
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
        if all(first in timings[index] and last in timings[index] for index in rounds):
            elapsed = [timings[index][last] - timings[index][first] for index in rounds]
            if min(elapsed) < 0:
                raise ValueError(f"Invalid {label} in {directory}")
            metrics[label] = elapsed
    if not {"Addon load (ms)", "Until first frame (ms)", "Until second frame (ms)"} <= metrics.keys():
        raise ValueError(f"Missing required startup timings in {directory}")
    metrics[MAIN_MEMORY] = [memory[index][0] for index in rounds]
    metrics[BROKER_MEMORY] = [memory[index][1] for index in rounds]
    metrics["BetterFriendlist including brokers after GC (KiB)"] = [sum(memory[index]) for index in rounds]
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
    return metrics, (*settings, friends, guild, *(view_order or ()), layout)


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
            if mode in {"GC", "StartupWindow"} and gc != "true":
                raise ValueError(f"Forced collection failed in {directory}/{phase}")
            metrics[f"{phase} (KiB)"] = float(kib)
            population[phase] = (friends, online, multi, changes)
        elif kind == "social-tab" and data[0]:
            metrics[f"{phase} ready (ms)"] = float(data[0])
        elif kind == "lod":
            metrics[f"{phase} loader (ms)"] = float(data[0])
        elif kind == "round":
            labels = ("first frame (ms)", "settled (ms)", "roster complete (ms)", "sampled peak (KiB)")
            for label, value in zip(labels, data[:len(labels)], strict=True):
                if value:
                    metrics[f"Round {phase} {label}"] = float(value)
            if len(data) > len(labels) and data[len(labels)] == "true" and not data[2]:
                reused_roster_rounds.add(f"Round {phase} roster complete (ms)")
    if mode == "StartupWindow":
        startup, config = load_combined(rows[1:], directory)
        # The startup loop repeats after reloads. Subsequent clicks run just once.
        phases = [f"startup{i+1}" for i in range(len(startup["Addon load (ms)"]))]
        if not {*phases, "open1", "closed1", "open2", "closed2"} <= population.keys():
            raise ValueError(f"Missing window comparison checkpoint in {directory}")
        startup["BFL family at startup after GC (KiB)"] = [metrics.pop(f"{phase} (KiB)") for phase in phases]
        for phase in phases:
            population.pop(phase)
        metrics["Closed round 2 minus round 1 (KiB)"] = metrics["closed2 (KiB)"] - metrics["closed1 (KiB)"]
        times = [value for key, value in metrics.items() if key.endswith(" loader (ms)")]
        if times:
            metrics["Combined companion loaders (ms)"] = sum(times)
        startup.update({key: [value] for key, value in metrics.items()})
        return run_id, revision, (mode, *environment, *config), startup, population, reused_roster_rounds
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
    combined = baseline[0][2][0] in COMBINED_MODES
    # Layout may change between builds, never between repetitions of one build.
    if len({run[2][:-1] if combined else run[2] for run in all_runs}) != 1:
        parser.error("Runs differ in mode, scenario, client, locale, style, theme or startup configuration")
    if any(len({(run[1], run[2]) for run in side}) != 1 for side in (baseline, candidate)):
        parser.error("Each side must use one build revision and broker layout")
    observed_metrics = set().union(*(run[3] for run in all_runs))
    if any(observed_metrics - run[3].keys() - run[5] for run in all_runs):
        parser.error("Runs have different measurement points")

    pair_count = len(baseline)
    if combined:
        pair_count *= len(baseline[0][3]["Addon load (ms)"])
    print(f"{baseline[0][1]} vs {candidate[0][1]} | {pair_count} matched pairs")
    if combined:
        print(f"Broker layout: {baseline[0][2][-1]} vs {candidate[0][2][-1]}")
    for index, (ref, change) in enumerate(zip(baseline, candidate, strict=True), start=1):
        if ref[4] != change[4]:
            print(f"Pair {index} differs in friend counts or event activity. Check comparability before accepting it.")
    if pair_count < 3:
        print("Fewer than three pairs. Preliminary results.")
    if any(run[5] for run in all_runs):
        print("Scan timings are only compared for rounds that scanned in every run.")
    for metric in baseline[0][3]:
        # Integrated broker memory cannot be isolated from the main addon.
        if combined and metric in {MAIN_MEMORY, BROKER_MEMORY} and any(run[2][-1] == "integrated" for run in all_runs):
            continue
        if any(metric not in run[3] for run in all_runs):
            continue
        ref = [value for run in baseline for value in run[3][metric]]
        change = [value for run in candidate for value in run[3][metric]]
        deltas = [b - a for a, b in zip(ref, change, strict=True)]
        if metric == "Addon load (ms)":
            metric = "Main TOC (ms)"
        if baseline[0][2][0] in {"StartupViews", "StartupWindow"} and len(ref) < pair_count:
            metric += f" ({len(ref)} workload pairs)"
        print(
            f"{metric}\t{median(ref):.2f} [{min(ref):.2f}–{max(ref):.2f}]\t"
            f"{median(change):.2f} [{min(change):.2f}–{max(change):.2f}]\t"
            f"{median(deltas):+.2f} paired median"
        )


if __name__ == "__main__":
    main()
