#!/bin/sh
# ./build.sh -> ./XENOGENESIS      ./build.sh dev -> build/xg-dev (headless stills + wav)
set -e; cd "$(dirname "$0")"; mkdir -p build
python3 tools/pack.py
F="-fobjc-arc -fno-stack-protector -ffast-math -Wno-everything -mmacosx-version-min=14.0 -arch arm64 -Ibuild -Isrc"
L="-framework Cocoa -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics -framework AudioToolbox -framework IOKit -lcompression"
if [ "$1" = dev ]; then clang -O2 -DDEV $F src/main.m $L -framework ImageIO -o build/xg-dev; exit; fi
clang -Oz -flto $F -fno-unwind-tables -fno-asynchronous-unwind-tables src/main.m $L -Wl,-dead_strip -Wl,-no_data_const -Wl,-x -o XENOGENESIS
strip -x XENOGENESIS 2>/dev/null; codesign -f -s - XENOGENESIS 2>/dev/null
S=$(stat -f %z XENOGENESIS); echo "XENOGENESIS: $S bytes"; [ "$S" -le 100000 ]
