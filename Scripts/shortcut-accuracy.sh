#!/bin/bash
# Silent, disconnected shortcut corpus. The test executable links no Skydive controls.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules .build/corpus
src=${1:-Sources}
cat "$src/Listener.swift" Tests/AccuracyTests.swift > .build/ShortcutReplay.swift
swiftc -O -module-cache-path .build/modules "$src/Core.swift" .build/ShortcutReplay.swift -o .build/shortcut-replay
voices=$(say -v '?')
clip() {
    local f=".build/corpus/$1"
    if [[ ! -s "$f.aiff" ]]; then
        say -v "$2" -r "$3" -o "$f-original.aiff" "$4."
        afconvert -f AIFC -d BEI16@48000 "$f-original.aiff" "$f.aiff"
    fi
}
: > .build/shortcuts.tsv
clip control-12 Samantha 175 'Can you write this prompt'
for voice in Samantha Daniel Karen; do
    grep -q "^$voice " <<< "$voices" || continue
    rate=175
    [[ "$voice" != Daniel ]] || rate=200
    [[ "$voice" != Karen ]] || rate=155
    i=0
    for phrase in "Skydive mute" "Skydive resume" "Skydive show controls" "Skydive stop listening" "End a call" "End the call" "Skydive confirm" "Skydive end call"; do
        i=$((i+1))
        id="shortcut-$voice-$i"
        clip "$id" "$voice" "$rate" "$phrase"
        [[ "$phrase" != "End the call" ]] || phrase="End a call"
        printf '%s\tclean\t%s\n' "$id" "$phrase" >> .build/shortcuts.tsv
        if [[ "$i" == 1 ]]; then
            printf '%s\tsoft\t%s\n%s\thiss\t%s\n' "$id" "$phrase" "$id" "$phrase" >> .build/shortcuts.tsv
        fi
        if [[ "$i" -le 2 || "$i" == 3 && "$voice" == Samantha ]]; then
            printf '%s\tconversation\t%s\n' "$id" "$phrase" >> .build/shortcuts.tsv
        fi
    done
done
i=0
for phrase in "Skydive mute the video" "Skydive music" "Do not Skydive mute" "Please say Skydive mute" "Skydive call" "Tell me how to end a call" "Skydive resume writing" "Skydive confirmed" "Skydive stop listening to me"; do
    i=$((i+1))
    clip "distractor-$i" Samantha 175 "$phrase"
    printf '%s\tclean\tignore\n' "distractor-$i" >> .build/shortcuts.tsv
done
.build/shortcut-replay all .build/shortcuts.tsv
