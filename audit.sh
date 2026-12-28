#!/bin/bash
# Run the same interaction tests with memory access checks enabled.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
core=(Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model}.swift)
swiftc -sanitize=address "${core[@]}" Sources/Caldas/Voice.swift Tools/Checks.swift -o .build/motion-asan
.build/motion-asan
swiftc -sanitize=address "${core[@]}" Sources/Caldas/{Drawing,Cleanup,CleanupArt,Desktop}.swift Tools/CleanupChecks.swift -o .build/cleanup-asan
.build/cleanup-asan
swiftc -sanitize=address "${core[@]}" Sources/Caldas/Ledges.swift Tools/WanderChecks.swift -o .build/wander-asan
.build/wander-asan
swiftc -sanitize=address "${core[@]}" Tools/FinneganChecks.swift -o .build/finnegan-asan
.build/finnegan-asan
swiftc -sanitize=address "${core[@]}" Sources/Caldas/Company.swift Tools/CompanyChecks.swift -o .build/company-asan
.build/company-asan
swiftc -sanitize=address "${core[@]}" Sources/Caldas/{GridRenderer,DuckRenderer,Ducky}.swift Tools/DuckChecks.swift -o .build/duck-asan
.build/duck-asan
