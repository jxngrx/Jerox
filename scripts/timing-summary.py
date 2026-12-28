#!/usr/bin/env python3
"""timing-summary.py <folder>: prints the harness timing files as a table."""
import glob
import json
import sys

for f in sorted(glob.glob(sys.argv[1] + "/*.json")):
    d = json.load(open(f))
    print(f"{d['label']}  screen {d['displayHz']} Hz, app paced at {d.get('pacedHz', '?')} Hz")
    for k in ("open", "close", "tab switch", "first tab visit", "interrupted"):
        r = d[k]
        print(f"   {k:16} late {r['late']:3} of {r['frames']:3} frames, in {r['changesWithLateFrame']:2} of {r['changes']:2} changes,"
              f" longest {r['longestMs']:5.1f} ms, hitch {r['hitchMsPerSecond']:5.1f} ms/s,"
              f" delay before motion {r['startDelayMs']:.0f} (max {r['startDelayMaxMs']:.0f}) ms")
