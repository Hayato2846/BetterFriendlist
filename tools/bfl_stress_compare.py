"""Cross-version checks supplement the strict unchanged-baseline verifier."""
from pathlib import Path
import json
import sys
import bfl_stress_verify as verify


def compare(reference, candidate):
    old, new = [json.loads((p/"manifest.json").read_text()) for p in (reference, candidate)]
    for key in ("lua", "python", "cpu", "platform", "seed"):
        assert old[key] == new[key], key
    for name in old["files"]:
        if name.replace(chr(92), "/").startswith("tools/"):
            assert new["files"][name] == old["files"][name], name
    baseline = verify.check(reference)
    result = verify.check(candidate, optimized=True)
    assert baseline.keys() == result.keys()
    for key, (samples, counts) in baseline.items():
        assert samples == result[key][0]
        if key[-1]=="recovery":
            assert counts[0] == 2*result[key][1][0]
        elif key[-1] in ("first","warm","quiet_reopen","expired","closed","status","burst","retry"):
            assert counts[:3] == result[key][1][:3],key
    print("Verified",len(result),"matched operations")


if __name__=="__main__":
    if not __debug__:
        raise RuntimeError("Enable assertions")
    compare(*map(Path,sys.argv[1:]))
