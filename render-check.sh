#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -whole-module-optimization -D OFFLINE_RENDER Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,GridRenderer,FinRenderer,Wander,Rig,Model,Renderer,Company}.swift Tools/{CompanyChecks,Framing}.swift -o .build/framing
.build/framing
