"""Exercise cross-version validation with synthetic mutations of real archives."""
from pathlib import Path
import tempfile
import unittest
import shutil
import sys
import csv
import json

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import bfl_stress_compare as compare
import bfl_stress


class Contract(unittest.TestCase):
    def test_comparison(self):
        ref=Path(sys.argv[1]) if len(sys.argv)>1 else Path("docs/perf330/clean")
        with tempfile.TemporaryDirectory() as temp:
            target=Path(temp)/"candidate"
            shutil.copytree(ref,target)
            manifest=json.loads((target/"manifest.json").read_text())
            manifest["files"]["Modules/FriendsList.lua"]="changed"
            (target/"manifest.json").write_text(json.dumps(manifest))
            with self.assertRaises(AssertionError):
                compare.compare(ref,target)
            with (target/"raw.csv").open() as f:
                rows=list(csv.DictReader(f))
            for row in rows:
                if row["operation"]=="recovery":
                    for field in ("accounts","games","characters","sorts","predicates","renders","updates","publications"):
                        row[field]=str(int(row[field])//2)
            def write():
                with (target/"raw.csv").open("w",newline="") as f:
                    writer=csv.DictWriter(f,fieldnames=list(rows[0]))
                    writer.writeheader()
                    writer.writerows(rows)
                bfl_stress.summarize(target)
            write()
            compare.compare(ref,target)
            for op,field in [("recovery","renders"),("first","accounts"),("typing","predicates")]:
                row=next(r for r in rows if r["operation"]==op and int(r["n"])>0)
                value=row[field]
                row[field]="0"
                write()
                with self.assertRaises(AssertionError):
                    compare.compare(ref,target)
                row[field]=value


if __name__=="__main__":
    unittest.main(argv=[sys.argv[0]])
