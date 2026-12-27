#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -O Sources/Caldas/{Dynamics,Antics,Motion,Wander,Rig,Model,Renderer}.swift Tools/Benchmark.swift -o .build/benchmark
.build/benchmark
