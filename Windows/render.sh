#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/windows Windows/art
swiftc -D OFFLINE_RENDER -O -target "$(uname -m)-apple-macos13.0" Sources/Caldas/{Dynamics,Antics,Motion,Finnegan,GridRenderer,DuckRenderer,Ducky,FinRenderer,PrankArt,Ledges,Errand,KittenHeist,Wander,Company,Cleanup,CleanupArt,Drawing,Model,Rig,Renderer}.swift Windows/Render.swift -o .build/windows/render
.build/windows/render
