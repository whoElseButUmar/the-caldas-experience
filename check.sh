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
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,GridRenderer,DuckRenderer,Ducky}.swift Tools/TransitionChecks.swift -o .build/transition-checks
.build/transition-checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,GridRenderer,DuckRenderer,Ducky,Ledges,Errand,KittenHeist,Company}.swift Tools/{MischiefChecks,HeistRehearsal}.swift -o .build/mischief-checks
.build/mischief-checks
swiftc Sources/Caldas/PetSession.swift Tools/SessionChecks.swift -o .build/session-checks
.build/session-checks
mkdir -p .build/menu-check
swiftc -target "$(uname -m)-apple-macos13.0" -parse-as-library -emit-library -emit-module -module-name Caldas -enable-testing \
    Sources/Caldas/*.swift -o .build/menu-check/libCaldas.dylib
swiftc -target "$(uname -m)-apple-macos13.0" -parse-as-library -I .build/menu-check -L .build/menu-check -lCaldas \
    Tools/MenuChecks.swift -o .build/menu-check/menus
.build/menu-check/menus -hideDucky NO -hideAmelia NO -hideCaldas NO -hideFinnegan NO -separateActivities YES
