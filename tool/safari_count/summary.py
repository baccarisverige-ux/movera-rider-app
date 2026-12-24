"""One line per build and size: starts, page errors, empty starts, named failed steps, taps that did nothing, times;
then every bad start, and the count of each failed step name."""
import json
import statistics as st
import sys
from pathlib import Path

for path in sorted(Path(sys.argv[1]).glob('*.jsonl')):
    rows = [json.loads(line) for line in path.read_text(encoding='utf-8').splitlines() if line]
    s = [r['surfaceMs'] for r in rows if r['surfaceMs'] is not None]
    c = [r['contentMs'] for r in rows if r['contentMs'] is not None]
    med = lambda v: int(st.median(v)) if v else None
    print(f"{path.stem}: starts {len(rows)}, with page error {sum(bool(r['errors']) for r in rows)}, "
          f"named step or BOOT_FAIL {sum(bool(r['bootFail']) for r in rows)}, no surface {sum(not r['surface'] for r in rows)}, "
          f"empty {sum(not r['content'] for r in rows)}, tap did nothing {sum(r['tapChanged'] is False for r in rows)} "
          f"(of them still before the tap {sum(r['tapChanged'] is False and r.get('stillBeforeTap') is True for r in rows)}), "
          f"with console error {sum(bool(r.get('consoleErrors')) for r in rows)}, "
          f"with failed request {sum(bool(r.get('failedRequests')) for r in rows)}, "
          f"surface ms median/max {med(s)}/{max(s, default=None)}, content ms median/max {med(c)}/{max(c, default=None)}")
    for r in rows:
        if r['errors'] or r['bootFail'] or not r['content']:
            print(f"  start {r['start']}: content {r['content']} tap {r['tapChanged']} errors {r['errors'][:2]} "
                  f"boot {r['bootFail'][:1]} console {r.get('consoleErrors', [])[:2]} "
                  f"failed {r.get('failedRequests', [])[:2]} {r['note']}")

names = {}
for path in sorted(Path(sys.argv[1]).glob('*.jsonl')):
    for line in path.read_text(encoding='utf-8').splitlines():
        for text in json.loads(line)['bootFail'] if line else []:
            key = (path.stem.split('-')[0], text.split('\n')[0][:120])
            names[key] = names.get(key, 0) + 1
for (build, text), n in sorted(names.items()):
    print(f"{build}: {n} x {text}")
