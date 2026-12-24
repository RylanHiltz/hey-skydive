#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
src=${1:-Sources}
cat "$src/Listener.swift" Tests/LatencyTests.swift > .build/ListenerWithTiming.swift
swiftc -O -module-cache-path .build/modules "$src/Core.swift" .build/ListenerWithTiming.swift -o .build/measure
if [[ ! -f .build/bench.aiff ]]; then
    say -v Samantha -o .build/bench.aiff 'Hey Skydive.'
    say -v Samantha -r 190 -o .build/bench-fast.aiff 'Hey Skydive.'
    afconvert -f AIFC -d BEI16@48000 .build/bench-fast.aiff .build/bench48.aiff
fi
.build/measure bench bench48 bench bench48 bench bench48
