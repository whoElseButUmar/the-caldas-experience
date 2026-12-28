#!/bin/bash
set -eu
cd "$(dirname "$0")"
out=../.build/windows
mkdir -p "$out"
export PATH="$out/bin:$PATH"
target="${TARGET:-x86_64}-w64-mingw32"
"$target-windres" App.rc -o "$out/$target.res.o"
"$target-clang++" -std=c++17 -Wall -Wextra -Werror -O2 -static -municode -mwindows -DUNICODE -D_UNICODE \
    Main.cpp "$out/$target.res.o" -o "$out/Caldas-${TARGET:-x86_64}.exe" \
    -lwindowscodecs -lole32 -lshell32 -lshcore -ldwmapi -lgdi32 -luser32 -ladvapi32 -lwtsapi32 -luuid
