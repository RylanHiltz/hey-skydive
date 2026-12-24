#!/bin/bash
# Replay only synthetic files against Listener. No AX, app or input device.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules .build/corpus
cat Sources/Listener.swift Tests/AccuracyTests.swift > .build/MicReplay.swift
swiftc -O -module-cache-path .build/modules Sources/Core.swift .build/MicReplay.swift -o .build/mic-replay
voices=$(say -v '?')
clip() {
    local f=".build/corpus/$1"
    if [[ ! -s "$f.aiff" ]]; then
        say -v "$2" -r "$3" -o "$f-original.aiff" "$4."
        afconvert -f AIFC -d BEI16@48000 "$f-original.aiff" "$f.aiff"
    fi
}
clip control-12 Samantha 175 "Can you write this prompt"
: > .build/mic.tsv
for voice in Samantha Daniel Karen; do
    grep -q "^$voice " <<< "$voices" || continue
    rate=175
    [[ "$voice" != Daniel ]] || rate=200
    [[ "$voice" != Karen ]] || rate=155
    id="unmute-$voice"
    clip "$id" "$voice" "$rate" "Skydive unmute"
    for env in clean conversation; do printf '%s\t%s\tSkydive unmute\n' "$id" "$env" >> .build/mic.tsv; done
    clip "on-mute-$voice" "$voice" "$rate" "Skydive on mute"
    printf '%s\tclean\tignore\n' "on-mute-$voice" >> .build/mic.tsv
    clip "shortcut-$voice-1" "$voice" "$rate" "Skydive mute"
    clip "shortcut-$voice-2" "$voice" "$rate" "Skydive resume"
    printf '%s\tclean\tSkydive mute\n%s\tclean\tSkydive resume\n' "shortcut-$voice-1" "shortcut-$voice-2" >> .build/mic.tsv
done
i=0
for phrase in "Do not Skydive unmute" "Skydive unmute the video" "Say Skydive unmute" "Unmute"; do
    i=$((i+1))
    clip "unmute-other-$i" Samantha 175 "$phrase"
    printf '%s\tclean\tignore\n' "unmute-other-$i" >> .build/mic.tsv
done
.build/mic-replay all .build/mic.tsv | tee .build/mic-results.tsv
awk -F '\t' '$3 != $4 {bad++} END {exit (NR < 9 || bad != 0)}' .build/mic-results.tsv
