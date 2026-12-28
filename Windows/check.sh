#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/live
sources=()
for name in $(cat Windows/Sources.txt); do
    sources+=("Sources/Caldas/$name.swift")
done
swiftc -D WINDOWS_PORT -parse-as-library -O -whole-module-optimization \
    "${sources[@]}" Windows/Vector.swift Windows/Live.swift Tools/WindowsChecks.swift \
    -o .build/live/exercise
.build/live/exercise
