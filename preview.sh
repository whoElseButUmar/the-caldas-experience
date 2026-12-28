#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -D OFFLINE_RENDER -O -target "$(uname -m)-apple-macos13.0" Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,GridRenderer,DuckRenderer,Ducky,FinRenderer,PrankArt,Ledges,Errand,Wander,Company,Cleanup,CleanupArt,Drawing,Model,Rig,Renderer}.swift Tools/{CompanyChecks,Preview}.swift -o .build/preview
.build/preview "${1:-.build/Caldas.mp4}" "${@:2}"
