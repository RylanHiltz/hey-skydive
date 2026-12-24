#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/modules
swiftc -module-cache-path .build/modules Sources/Core.swift Sources/Listener.swift Tests/CoreTests.swift -o .build/check
.build/check
plutil -lint Resources/Info.plist
swiftc -module-cache-path .build/modules Sources/Core.swift Sources/ControlAccess.swift Sources/Skydive.swift Tests/AccessTests.swift -o .build/check-access
.build/check-access
swiftc -module-cache-path .build/modules Sources/Core.swift Sources/Model.swift Tests/ModelTests.swift -o .build/check-model
.build/check-model
swiftc -module-cache-path .build/modules Sources/Updates.swift Tests/UpdateTests.swift -o .build/check-updates
.build/check-updates
