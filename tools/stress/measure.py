"""Run from repo root. Reconstruct each isolated change from the pinned archive."""
import csv
import hashlib
import json
from pathlib import Path
import subprocess
import tempfile
import zipfile

src = Path("docs/perf330/source.zip")
out = Path("docs/perf330-ziel2")
pairs = {"B1":["b1"], "B2":["b2","privacy"], "C1":["c1"], "C2":["compat","c2"], "C3":["c3"]}
stages = json.loads((out/"stages.json").read_text())
digest = lambda data: hashlib.sha256(data).hexdigest()


def run():
    assert digest(src.read_bytes())=="90fbcd94fa3f6f3e1c357b624292b0f5b70d0f09a5cd0c53de73596dd042c5c4"
    report = {}
    with tempfile.TemporaryDirectory(prefix="BFL330-") as tmp, zipfile.ZipFile(src) as archive, (out/"abba.csv").open("w",newline="") as stream:
        writer=csv.writer(stream)
        writer.writerow("package block arm operation flavor n trial ms accounts layout renders provider nickname netKiB".split())
        root=Path(tmp)
        archive.extractall(root)
        paths={p for _,p,_ in stages}
        for package in [*pairs,"all"]:
            for block in range(1,4):
                for arm in ("A1","B1","B2","A2"):
                    for path in paths:
                        data=archive.read(path)
                        if arm.startswith("B"):
                            for name,p,patch in stages:
                                if p!=path or (package!="all" and name not in pairs[package]):
                                    continue
                                for item in patch:
                                    eol=b"\r\n" if b"\r\n" in data else b"\n"
                                    x,y=[t.encode().replace(b"\n",eol) for t in item[:2]]
                                    assert data.count(x)==(item[2] if len(item)>2 else 1)
                                    data=data.replace(x,y)
                            if package=="all":
                                assert data==Path(path).read_bytes()
                        (root/path).write_bytes(data)
                        report.setdefault(package+arm[0],{})[path]=digest(data)
                    for n,f in [(600,"retail"),(50,"retail"),(600,"forever"),(600,"classic")]:
                        cmd=["lua","tools/stress/regression.lua","measure",str(root),package,str(n),f]
                        lines=subprocess.check_output(cmd,text=True).splitlines()
                        assert len(lines)>=5
                        for line in lines:
                            writer.writerow([package,block,arm,*line.split("\t")])
                stream.flush()
                print(package,block,flush=True)
    (out/"sources-abba.json").write_text(json.dumps(report,indent=2))


if __name__=="__main__":
    if not __debug__:
        raise RuntimeError("Enable assertions")
    run()
