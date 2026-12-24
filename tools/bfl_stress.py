"""Run from repository root with Python 3.11+ and Lua 5.4. No client or network access."""
import csv
import hashlib
import json
import math
import platform
import random
import statistics
import subprocess
import sys
from pathlib import Path
from collections import defaultdict

SIZES = (0, 50, 100, 200, 300, 400, 500, 550, 599, 600, 601)
FLAVORS = ("retail", "forever", "classic")
FIELDS = "flavor n percent wow run operation ms accounts games characters timers sorts predicates renders updates publications queued".split()


def hashes():
    files = [Path(f) for f in subprocess.check_output(
        ["git","ls-files","--cached","--others","--exclude-standard","-z"]
    ).decode().rstrip("\0").split("\0")]
    files += [Path("tools/bfl_stress.py"), Path("tools/BFL-Stress.lua")]
    return {str(p): hashlib.sha256(p.read_bytes()).hexdigest() for p in set(files)
            if (p.parts[0] not in ("docs", "tools") and p.suffix in (".lua", ".xml", ".toc"))
            or p.name in ("BFL-Stress.lua", "BFL-PerformanceSmoke.lua", "BFL-FriendsListStartupSmoke.lua", "bfl_stress.py")}


def summarize(out):
    data = defaultdict(list)
    with (out/"raw.csv").open() as f:
        for row in csv.reader(f):
            if row[0] != "flavor":
                data[(*row[:4],row[5])].append(list(map(float,row[6:])))
    with (out/"stats.csv").open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(FIELDS[:4]+["operation","samples","median","p95","p99","max"]+FIELDS[7:])
        for key, rows in sorted(data.items()):
            ms,*counts = zip(*rows)
            def percentile(p):
                return sorted(ms)[math.ceil(len(ms)*p)-1]
            w.writerow([*key,len(ms),statistics.median(ms),percentile(.95) if len(ms)>=20 else "",
                        percentile(.99) if len(ms)>=100 else "",max(ms),*map(statistics.median,counts)])


def run(out, seed):
    if not __debug__:
        raise RuntimeError("Enable Python assertions")
    out.mkdir(parents=True,exist_ok=False)
    initial = hashes()
    meta = dict(seed=seed, lua=subprocess.check_output(["lua","-v"],text=True).strip(),
                platform=platform.platform(), cpu=platform.processor(), python=sys.version, files=initial)
    (out/"manifest.json").write_text(json.dumps(meta,indent=2))
    jobs = [(f,n,50,8 if n else 0,i,0) for f in FLAVORS for n in SIZES for i in range(1,6)]
    jobs += [(f,600,p,8,i,0) for f in FLAVORS for p in (0,25,75,100) for i in range(1,4)]
    jobs += [("retail",600,50,8,i,0) for i in range(6,21)]
    jobs += [("retail",600,50,0,i,0) for i in range(1,6)]
    rng = random.Random(seed)
    rng.shuffle(jobs)
    jobs += [("retail",600,50,8,21,1000)]
    with (out/"raw.csv").open("w",newline="") as f, (out/"heap.csv").open("w",newline="") as h:
        raw,heap=csv.writer(f),csv.writer(h)
        raw.writerow(FIELDS)
        heap.writerow(FIELDS[:5]+["phase","beforeGC","afterGC"])
        for flavor in FLAVORS:
            subprocess.run(["lua","tools/BFL-Stress.lua",flavor,"600","50","8","5"],
                           stdout=subprocess.DEVNULL,check=True)
        for job in jobs:
            print(*job,flush=True)
            result = subprocess.check_output(["lua","tools/BFL-Stress.lua",*map(str,job[:4]),str(job[-1])],
                                             text=True,timeout=240)
            for line in result.splitlines():
                op,*values=line.split("\t")
                if op=="heap":
                    heap.writerow([*job[:5],*values])
                elif op=="batch":
                    n=job[1]
                    assert int(values[0])==(15 if n>600 else 20 if n>300 else 25)
                else:
                    assert len(values)==11,line
                    raw.writerow([*job[:5],op,*values])
    if initial!=hashes():
        raise RuntimeError("Inputs changed during the benchmark")
    summarize(out)
    print("verified",len(jobs),"jobs")


if __name__=="__main__":
    run(Path(sys.argv[1]), int(sys.argv[2]))
