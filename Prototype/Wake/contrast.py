"""Synthetic counterexamples recorded at the enrollment rate, never test rate."""
from pathlib import Path
import subprocess, hashlib

def fingerprint(path):
    data = path.read_bytes()
    # Only compare the AIFF sound data, excluding container metadata.
    start = data.index(b'SSND') + 8
    size = int.from_bytes(data[start-4:start], 'big')
    content = data[start+8:start+size]
    assert len(content) > 10000
    return hashlib.sha256(content).digest()
corpus=Path('.build/corpus')
for voice in ['Moira','Samantha','Tessa','Karen']:
    for i,phrase in enumerate(['Hey skydiver','Play Skydive','Hey Sky Drive','They skydive','Hey Sky','Hey skydiving'],1):
        out=corpus / f'{voice}-ref{i}.aiff'
        src=corpus / 'contrast.aiff'
        if not out.exists():
            for rate in (145, 135):
                try:
                    subprocess.run(['/usr/bin/say','-v',voice,'-r',str(rate),'-o',str(src),phrase+'.'],check=True,timeout=8)
                    subprocess.run(['/usr/bin/afconvert','-f','AIFC','-d','BEI16@48000',str(src),str(out)],check=True,timeout=10)
                    break
                except subprocess.TimeoutExpired:
                    if rate==135: raise
        assert out.stat().st_size > 10000
    refs = [corpus / f'{voice}-145.aiff'] + [corpus / f'{voice}-ref{i}.aiff' for i in range(1,7)]
    tests = [corpus / f'{voice}-{label}.aiff' for label in ['175','205','inline'] + [f'n{i}' for i in range(1,18)]]
    if set(map(fingerprint,refs)) & set(map(fingerprint,tests)):
        raise ValueError(f'Enrollment overlaps evaluation for {voice}')
