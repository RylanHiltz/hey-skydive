"""Create a silent, file-only synthetic corpus. Run in an empty scratch directory."""
import pathlib, subprocess
root = pathlib.Path('.build/corpus')
root.mkdir(parents=True, exist_ok=True)
def run(*args):
    subprocess.run(args, check=True, timeout=20)
def synth(name, voice, rate, phrase):
    out = root / (name + '.aiff')
    if out.exists() and out.stat().st_size > 10000:
        return
    src = root / 'synthesis.aiff'
    run('/usr/bin/say','-v',voice,'-r',str(rate),'-o',str(src),phrase+'.')
    run('/usr/bin/afconvert','-f','AIFC','-d','BEI16@48000',str(src),str(out))
    if out.stat().st_size < 10000:
        raise RuntimeError('Empty speech file for ' + voice)
controls = ['Hey skydiver', 'Play Skydive', 'Hey Sky Drive', 'They skydive', 'Hey Sky',
            'Hey skydiving', 'Okay Skydive', 'Skydive', 'Hey sky diver', 'Hey Skylar',
            "Let's go skydiving", 'Can you write this prompt', 'Hey side eye', 'Try Sky Drive',
            'Skydive mute', 'The sky is blue today', 'Send this to the next agent']
sets = {'test':['Samantha','Tessa','Karen'], 'dev':['Moira'], 'train':['Daniel','Rishi']}
for split,voices in sets.items():
    with open(split+'.tsv','w') as f:
        for voice in voices:
            for rate in (145,175,205):
                synth(f'{voice}-{rate}',voice,rate,'Hey Skydive')
            for profile,rate in [('normal',175),('normal',145),('normal',205),('soft',175),
                                 ('reduced',175),('reducedNoise',175),('fan',205),('hiss',205)]:
                print(f'{voice}-{rate}',profile,'voice',sep='\t',file=f)
            if split != 'train':
                synth(voice+'-inline',voice,175,'Hey Skydive, write a prompt for Atlas')
                print(voice+'-inline','normal','draft',sep='\t',file=f)
            for i,phrase in enumerate(controls,1):
                if split == 'train' and (voice != 'Daniel' or i > 4): break
                name = f'{voice}-n{i}'
                synth(name,voice,175,phrase)
                print(name,'normal','ignore',sep='\t',file=f)
                if i in (1,2,3,4,6,8) and split != 'train':
                    print(name,'reducedNoise','ignore',sep='\t',file=f)
