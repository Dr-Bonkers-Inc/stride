"""Reject bad frames even when the final position happens to be correct."""
from collections import Counter
from copy import deepcopy
import json
from pathlib import Path
import sys

from strict import validate

base = Path(sys.argv[1])
cases = json.loads((base/'smooth.json').read_text()) + json.loads((base/'precise.json').read_text())
probes = json.loads((base/'probes.json').read_text())
if len(cases) != 2688 or len(probes) != 1056:
    sys.exit('Incomplete emulator run')

failures = Counter()
for run in cases:
    for error in validate(run):
        failures[(run['test'], error)] += 1
for run in probes:
    if not run['frames'] or any(frame['issue'] for frame in run['frames']):
        failures[(run['name'], 'Coordinate or screen mismatch')] += 1
if failures:
    sys.exit(str(failures))

# Check the checker. Each corrupted sequence must be rejected.
def altered(run, index, **values):
    changed = deepcopy(run)
    changed['frames'][index].update(values)
    if not validate(changed):
        sys.exit(f"Checker missed {run['test']} at sample {index}")
    return 1

caught = 0
for run in cases:
    edge = 0 if run['left'] else 2055
    if run['test'] == 'middle':
        caught += altered(run, 8, y=run['frames'][8]['y'] + 35)
        caught += altered(run, 8, x=edge + (3 if run['left'] else -3))
    elif run['test'] == 'continuous':
        caught += altered(run, -1, x=run['frames'][-1]['x'] + (-600 if run['left'] else 600))
    elif run['test'] == 'snap' and not run['left']:
        caught += altered(run, -1, x=edge)
    elif run['test'] == 'reverse':
        caught += altered(run, 1, x=1012)
if caught != 864:
    sys.exit('Incomplete injected fault coverage')
print(f'Passed {len(cases)} standard replays and {len(probes)} adversarial replays.')
print(f'Detected {caught} of {caught} injected faults across both smoothing modes.')
