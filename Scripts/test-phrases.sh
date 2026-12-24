#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
cat Sources/Listener.swift Tests/SpeechTests.swift > .build/LocalPhraseFixture.swift
swiftc -module-cache-path .build/modules Sources/Core.swift .build/LocalPhraseFixture.swift -o .build/phrase-check
failures=0
check_phrase() {
    say -v Samantha -o ".build/$1.aiff" "$2"
    .build/phrase-check "$1" || failures=$((failures + 1))
}
for phrase in "Skydive mute" "Skydive resume" "Skydive end call" "End a call" "Skydive confirm" "Skydive show controls" "Skydive stop listening"; do
    check_phrase "$phrase" "$phrase."
done
check_phrase "End a call" "End the call."
check_phrase ignore "Tell me how to end a call."
check_phrase ignore "Skydive mute the video."
check_phrase ignore "Do not Skydive end call."
check_phrase ignore "Skydive call."
check_phrase ignore "Skydive music."
check_phrase ignore "Skydive and call."
echo "Speech command failures: $failures"
exit "$failures"
