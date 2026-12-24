#!/bin/bash
# Challenge the shorter pause with quotes, negations, ambiguous commands
# and an incomplete pause. Only generated test files enter the replay.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules .build/corpus
cat Sources/Listener.swift Tests/AccuracyTests.swift > .build/BoundaryReplay.swift
swiftc -O -module-cache-path .build/modules Sources/Core.swift .build/BoundaryReplay.swift -o .build/boundary-replay
clip() {
    local f=".build/corpus/$1"
    if [[ ! -s "$f.aiff" ]]; then
        say -v Samantha -r 175 -o "$f-original.aiff" "$2."
        afconvert -f AIFC -d BEI16@48000 "$f-original.aiff" "$f.aiff"
    fi
}
clip control-12 'Can you write this prompt'
clip do-not 'Do not'
clip please-say 'Please say'
clip shortcut-Samantha-1 'Skydive mute'
clip shortcut-Samantha-2 'Skydive resume'
clip shortcut-Samantha-4 'Skydive stop listening'
clip shortcut-Samantha-7 'Skydive confirm'
clip shortcut-Samantha-8 'Skydive end call'
clip distractor-1 'Skydive mute the video'
cat > .build/guard.tsv <<'CASES'
shortcut-Samantha-1	negated	ignore
shortcut-Samantha-2	quoted	ignore
shortcut-Samantha-1	shortPause	ignore
shortcut-Samantha-7	conversation	ignore
shortcut-Samantha-8	conversation	ignore
distractor-1	conversation	ignore
shortcut-Samantha-4	conversation	Skydive stop listening
CASES
.build/boundary-replay all .build/guard.tsv | awk -F '\t' '{print; if ($3 != $4) errors++; n++} END {exit (n != 7 || errors != 0)}'
