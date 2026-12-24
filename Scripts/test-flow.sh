#!/bin/bash
# Offline end-to-end test. Compile without the system mic tap, real Skydive
# process, Accessibility implementation or any settings/authorization calls.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
{
    sed '/^    func start() {/,/^    }$/d' Sources/Listener.swift
    sed -n '/^protocol SessionMenuItem/,/^extension AXUIElement/{ /^extension AXUIElement/!p; }' Sources/Skydive.swift
    sed -n '/^@MainActor enum ControlAccess {/,/^}$/p' Tests/ModelTests.swift
    cat Tests/ShortcutFlow.swift
} > .build/Offline.swift
swiftc -module-cache-path .build/modules Sources/Core.swift Sources/Model.swift .build/Offline.swift -o .build/flow
for phrase in "Skydive mute" "Skydive resume" "Skydive unmute" "End a call" "Skydive confirm" "Skydive show controls" "Skydive stop listening"; do
    say -v Samantha -o ".build/$phrase.aiff" "$phrase."
done
.build/flow
