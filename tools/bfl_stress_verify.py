"""Cross-check two BFL stress archives using raw observations, independent of the runner."""
from collections import Counter, defaultdict
from pathlib import Path
import csv
import json
import math
import statistics
import sys


def rows(p):
    with p.open(encoding="utf-8", newline="") as src:
        yield from csv.DictReader(src)


def key(r):
    return r["flavor"], int(r["n"]), int(r["percent"]), int(r["wow"])


def check(p, *, optimized=False):
    groups = defaultdict(list)
    jobs = defaultdict(Counter)
    checks = Counter()
    for r in rows(p/"raw.csv"):
        k = key(r)
        op, job = r["operation"], (*k, int(r["run"]))
        jobs[job][op] += 1
        groups[k + (op,)].append(r)
        assert all(float(v) >= 0 and math.isfinite(float(v)) for v in list(r.values())[6:])
        n = k[1]
        if op in ("first", "expired", "retry", "recovery", "single", "status", "burst"):
            expected = {"single":n+1, "recovery":n if optimized else 2*n, "status":n+min(n,100),
                        "burst":n+min(n,100)}.get(op, n)
            assert int(r["accounts"]) == expected, (job, op, r)
        if op == "recovery":
            builds = 1 if optimized else 2
            assert int(r["sorts"]) == builds and int(r["renders"]) == builds, (job, r)
            assert int(r["characters"]) == builds*k[3]
            if k[0] != "classic":
                assert int(r["publications"]) == builds
        if op in ("setup", "warm", "quiet_reopen", "draft", "typing", "groups"):
            assert int(r["accounts"]) == 0
        if op == "typing":
            assert int(r["predicates"]) == 10*(n+k[3])
        if op == "closed":
            assert int(r["renders"]) == 0
    sizes = {0,50,100,200,300,400,500,550,599,600,601}
    for flavor in ("retail","classic","forever"):
        assert {k[1] for k in jobs if k[0]==flavor} == sizes
        assert {k[2] for k in jobs if k[0]==flavor and k[1]==600} == {0,25,50,75,100}
    assert len(jobs)==222
    for job, ops in jobs.items():
        required = "setup first unchanged warm expired"
        if job[1]:
            required += (" groups reassign draft smart_only typing collapse expand single status burst closed"
                         " changed partial retry recovery quiet_event quiet_reopen filter_custom_filter_7")
            sorts = {s[5:] for s in ops if s.startswith("sort_")}
            assert len(sorts)>=10 and sorts=={s[7:] for s in ops if s.startswith("switch_")}
            assert len([s for s in ops if s.startswith("filter_")])>=11
        assert all(ops[op]==1 for op in required.split())
        for i in range(5):
            assert ops[f"cycle{i}"]==(200 if job==("retail",600,50,8,21) else 0)
    for r in rows(p/"heap.csv"):
        checks[(*key(r),int(r["run"]),r["phase"])]+=1
        assert math.isfinite(float(r["afterGC"]))
    assert len(checks)==4*len(jobs)+10 and all(v==1 for v in checks.values())
    for job in jobs:
        for phase in ("startup","open","warm","idle"):
            assert checks[(*job,phase)]==1
    for i in range(100,1001,100):
        assert checks[("retail",600,50,8,21,f"idle{i}")]==1
    results = {}
    for stat in rows(p/"stats.csv"):
        k = (*key(stat),stat["operation"])
        raw = groups.pop(k)
        ms = sorted(float(r["ms"]) for r in raw)
        assert int(stat["samples"])==len(ms)
        assert statistics.median(ms)==float(stat["median"]) and ms[-1]==float(stat["max"])
        for quantile in (95,99):
            v=stat["p"+str(quantile)]
            assert (float(v)==ms[(len(ms)*quantile-1)//100] if len(ms)>=(20 if quantile==95 else 100) else v=="")
        counts=[]
        for field in list(stat)[10:]:
            m=statistics.median(int(r[field]) for r in raw)
            assert float(stat[field])==m
            counts.append(m)
        results[k]=(len(ms),counts)
    assert not groups
    print(p, len(jobs), "jobs",len(results),"summaries",len(checks),"heap checkpoints")
    return results


if __name__=="__main__":
    if not __debug__:
        raise RuntimeError("Enable assertions")
    a,b=map(Path,sys.argv[1:])
    x,y=[json.loads((p/"manifest.json").read_text()) for p in (a,b)]
    assert x["files"]==y["files"] and x["seed"]!=y["seed"]
    first,second=check(a),check(b)
    assert first.keys()==second.keys()
    differences=[k for k in first if first[k]!=second[k]]
    print("different sample counts or median counters",len(differences),differences[:10])
    assert not differences
