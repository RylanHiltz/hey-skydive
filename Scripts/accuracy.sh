#!/bin/bash
# Replay only local files using the production gate, recognizer and wake decision.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules .build/corpus
src=${1:-Sources}
group=${2:-all}
cat "$src/Listener.swift" Tests/AccuracyTests.swift > .build/ListenerWithCorpus.swift
swiftc -O -module-cache-path .build/modules "$src/Core.swift" .build/ListenerWithCorpus.swift -o .build/accuracy
voices=$(say -v '?')
clip() {
    local f=".build/corpus/$1"
    if [[ ! -s "$f.aiff" ]]; then
        say -v "$2" -r "$3" -o "$f-original.aiff" "$4"
        afconvert -f AIFC -d BEI16@48000 "$f-original.aiff" "$f.aiff"
    fi
}
: > .build/corpus.tsv
for voice in Samantha Daniel Karen Moira Tessa Rishi; do
    grep -q "^$voice " <<< "$voices" || continue
    if [[ "$group" == mix ]]; then
        clip "$voice-175" "$voice" 175 "Hey Skydive."
        printf '%s\tmix\tvoice\n' "$voice-175" >> .build/corpus.tsv
        continue
    fi
    for rate in 145 205; do
        clip "$voice-$rate" "$voice" "$rate" "Hey Skydive."
    done
    for env in clean fast soft hiss fan; do
        rate=145
        if [[ "$env" == fast || "$env" == hiss ]]; then rate=205; fi
        printf '%s\t%s\tvoice\n' "$voice-$rate" "$env" >> .build/corpus.tsv
    done
done
i=0
for phrase in "Hey skydiver" "Play Skydive" "Hey Sky Drive" "They skydive" "Hey Sky" "Hey skydiving" "Okay Skydive" "Skydive" "Hey sky diver" "Hey Skylar" "Let's go skydiving" "Can you write this prompt"; do
    i=$((i+1))
    clip "control-$i" Samantha 175 "$phrase."
    expected=ignore
    if [[ "$phrase" == "Hey Sky" ]]; then expected=voice; fi
    if [[ "$group" == mix ]]; then
        printf '%s\tmix\t%s\n' "control-$i" "$expected" >> .build/corpus.tsv
        if [[ "$i" == 6 ]]; then break; fi
    else
        printf '%s\tclean\t%s\n' "control-$i" "$expected" >> .build/corpus.tsv
    fi
done
.build/accuracy "$group"
