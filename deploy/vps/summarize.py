"""Summarize sample.sh cgroup v2 counters. Use one file per service and interval."""
import json
from pathlib import Path
import statistics
import sys

streams = []
for filename in sys.argv[1:]:
    with Path(filename).open(encoding="utf-8-sig") as stream:
        rows = [list(map(float, line.split())) for line in stream if line.strip()]
    if len(rows) < 2 or any(len(row) != 9 for row in rows):
        raise SystemExit("Incomplete sample file " + filename)
    streams.append(rows)
    durations = [(b[0]-a[0]) for a,b in zip(rows,rows[1:])]
    if min(durations) <= 0 or any(b[1] < a[1] for a,b in zip(rows,rows[1:])):
        raise SystemExit("Counters reset. Record each container lifetime separately.")
    cpu = [(b[1]-a[1])/10000/dt for a,b,dt in zip(rows,rows[1:],durations)]
    summary = {"file":Path(filename).name, "samples":len(rows),
               "cpuPct":round((rows[-1][1]-rows[0][1])/10000/sum(durations),2),
               "peakCpuPct":round(max(cpu),2), "throttledSec":round((rows[-1][2]-rows[0][2])/1e6,2)}
    for i,key in enumerate(("rssSum","rssFileSum","current","workingSet","file","anonymous"),3):
        values = [row[i]/1048576 for row in rows]
        summary[key+"MiB"] = {"median":round(statistics.median(values),1),
                              "peak":round(max(values),1),"last":round(values[-1],1)}
    print(json.dumps(summary))

# Pair samples on the same host's monotonic uptime. Avoid adding separate high
# water marks or treating shared RSS mappings as distinct physical pages.
if len(streams) == 2:
    a,b = streams
    pairs = []
    i = j = 0
    while i < len(a) and j < len(b):
        delta = a[i][0] - b[j][0]
        if abs(delta) <= 1:
            pairs.append((a[i][6]+b[j][6])/1048576)
            i += 1
            j += 1
        elif delta < 0:
            i += 1
        else:
            j += 1
    if pairs:
        print(json.dumps({"pairedWithinOneSecond":len(pairs), "combinedWorkingSetMiB":{
            "median":round(statistics.median(pairs),1),"peak":round(max(pairs),1)}}))
