"""Compare only the same unseen files. A local shortcut callback isn't a wake."""
from pathlib import Path
from statistics import median
import csv

def read(name):
    rows = {}
    with Path(name+'.tsv').open() as f:
        for row in csv.reader(f, delimiter='\t'):
            file, profile, label, action, ms = row[:5]
            if file.endswith('-145'): continue
            key=(file,profile,label)
            assert key not in rows
            rows[key]=(action,int(ms))
    return rows

def wake(result): return result[0] in {'voice','draft'}
def med(values): return median(values) if values else '—'

apple=read('apple')
assert len(apple)==93
positives=[k for k in apple if k[2]=='voice']
inline=[k for k in apple if k[2]=='draft']
controls=[k for k in apple if k[2]=='ignore']
weak=[k for k in positives if k[1] in ('reduced','reducedNoise')]
assert (len(positives),len(inline),len(controls),len(weak))==(21,3,69,6)
print('Method | wake /21 | softened /6 | false /69 | inline /3 | median ms | paired hits | Apple paired ms | method paired ms')
for name in ['apple','generic','generic-relaxed','personal','personal-relaxed','contrast','contrast-relaxed']:
    r=read(name)
    assert r.keys()==apple.keys()
    if name in ('personal','contrast-relaxed'):
        timed=read(name+'-paced')
        assert all(k in positives and r[k][0]==a[0] for k,a in timed.items())
        assert all(k in timed for k in positives if wake(r[k]))
        r.update(timed)
    hits=[k for k in positives if r[k][0]=='voice']
    common=[k for k in hits if apple[k][0]=='voice']
    fp=[k for k in controls if wake(r[k])]
    print(name,len(hits),sum(k in weak for k in hits),len(fp),sum(wake(r[k]) for k in inline),
          med([r[k][1] for k in hits]),len(common),med([apple[k][1] for k in common]),
          med([r[k][1] for k in common]),sep=' | ')
    if name in ('contrast-relaxed','contrast','personal'):
        print('  False wakes:', ', '.join(a+'/'+p for a,p,_ in fp) or 'none')
