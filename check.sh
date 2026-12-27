#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Rig,Model,Voice}.swift Tools/Checks.swift -o .build/checks
.build/checks
swiftc Sources/Caldas/{Dynamics,Antics,Motion,Rig,Model,Drawing,Cleanup,CleanupArt,Desktop}.swift Tools/CleanupChecks.swift -o .build/cleanup-checks
.build/cleanup-checks
