#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -O -whole-module-optimization Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,GridRenderer,DuckRenderer,FinRenderer,Wander,Rig,Model,Renderer}.swift Tools/DetailChecks.swift -o .build/detail-checks
.build/detail-checks
