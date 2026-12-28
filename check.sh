#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,Voice}.swift Tools/Checks.swift -o .build/checks
.build/checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,Drawing,Cleanup,CleanupArt,Desktop}.swift Tools/CleanupChecks.swift -o .build/cleanup-checks
.build/cleanup-checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,Ledges}.swift Tools/WanderChecks.swift -o .build/wander-checks
.build/wander-checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model}.swift Tools/FinneganChecks.swift -o .build/finnegan-checks
.build/finnegan-checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,Company}.swift Tools/CompanyChecks.swift -o .build/company-checks
.build/company-checks
swiftc Tools/Updater/{Release,Installer}.swift Tools/UpdateChecks.swift -o .build/update-checks
.build/update-checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,GridRenderer,DuckRenderer,Ducky}.swift Tools/DuckChecks.swift -o .build/duck-checks
.build/duck-checks
