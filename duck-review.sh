#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -O -D OFFLINE_RENDER Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,Wander,Rig,Model,Drawing,GridRenderer,DuckRenderer,Ducky}.swift Tools/DuckReview.swift -o .build/duck-review
.build/duck-review
