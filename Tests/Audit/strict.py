"""Second opinion on simulated output. Never reads a live app or pointer."""
def display(x):
    return 'left' if x<0 else ('right' if x>=2056 else 'centre')

def validate(case):
    name=case['test']
    left=case['left']
    target='left' if left else 'right'
    x=-2 if left else 2056
    y=case['targetY']
    frames=case['frames']
    errors=[]
    if not case['passed']:errors.append('Original check failed')
    if name in ('continuous','middle'):
        crossed=False
        for j,f in enumerate(frames):
            if display(f['x']) == target:
                if abs(f['y']-y)>1: errors.append('Wrong height on neighbour')
                if crossed:
                    if abs(f['x']-frames[j-1]['x'] - (-1 if left else 1)*case['speed'])>1:
                        errors.append('Forward motion discontinuity')
                elif abs(f['x']-x)>1: errors.append('First landing missed receiving edge')
                crossed=True
            elif crossed: errors.append('Momentary return to main')
            elif display(f['x'])!='centre': errors.append('Unrelated screen')
        if not crossed: errors.append('Never crossed')
    if name in ('snap','menu','drag','diagonal','reverse'):
        if display(frames[-1]['x'])!=target: errors.append('Wrong display despite coordinate tolerance')
        if name=='reverse':
            origin=0 if left else 2054
            if abs(frames[1]['x']-origin)>1: errors.append('Reversal missed centre edge')
    if name in ('stop','pullback'):
        if any(display(f['x'])!='centre' for f in frames): errors.append('Unexpected transfer')
    return errors
