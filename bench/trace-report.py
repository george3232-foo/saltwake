#!/usr/bin/env python3
"""Summarise the six-shot automated camera trace, retaining hitch frames."""
from pathlib import Path
import json,sys,math,statistics
raw=json.loads(Path(sys.argv[1]).read_text());names=['ridge','scan','overload','crossing','east','return']
result={k:v for k,v in raw.items() if k!='frames'}
for i in range(7):
 f=[e for e in raw['frames'] if e[0]==i or i==6]
 if not f:continue
 ms=sorted(x[1] for x in f);p=lambda q:ms[math.ceil(len(f)*q)-1]
 result[names[i] if i<6 else 'overall']=dict(samples=len(f),median_fps=round(1000/statistics.median(ms),1),mean_fps=round(1000/statistics.mean(ms),1),p95_ms=p(.95),p99_ms=p(.99),max_ms=max(ms),draws_max=max(e[2] for e in f),primitives_max=max(e[3] for e in f),vram_mib=max(e[4] for e in f))
print(json.dumps(result,indent=2))
