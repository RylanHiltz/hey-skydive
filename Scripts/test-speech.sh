#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
cat Sources/Listener.swift Tests/SpeechTests.swift > .build/ListenerWithFixture.swift
swiftc -module-cache-path .build/modules Sources/Core.swift .build/ListenerWithFixture.swift -o .build/speech-check
check_phrase() {
    say -v Samantha -o ".build/$1.aiff" "$2"
    .build/speech-check "$1"
}
check_phrase draft 'Hey Skydive, can you write this prompt for Atlas?'
check_phrase voice 'Hey Skydive.'
.build/speech-check voice immediate
.build/speech-check voice quiet
.build/speech-check voice right
check_phrase ignore 'Can you write this prompt for Atlas?'
swiftc -module-cache-path .build/modules Tests/PausedRequest.swift -o .build/paused-request
.build/paused-request
.build/speech-check draft350
.build/speech-check draft500
# Exercise the native 48 kHz microphone rate at another speech tempo.
say -v Samantha -r 190 -o .build/fast.aiff 'Hey Skydive.'
afconvert -f AIFC -d BEI16@48000 .build/fast.aiff .build/voice48.aiff
.build/speech-check voice48
# Additional local voices are optional. Never fetch a missing voice.
voices=$(say -v '?')
for voice in Daniel Karen; do
    if grep -q "^$voice " <<< "$voices"; then
        echo "Checking $voice"
        say -v "$voice" -o .build/voice.aiff 'Hey Skydive.'
        .build/speech-check voice
    fi
done
check_phrase voice 'Hey Sky.'
check_phrase draft 'Hey Sky, can you write this prompt for Atlas?'
check_phrase ignore 'Play Skydive'
check_phrase ignore 'Hey skydiver'
