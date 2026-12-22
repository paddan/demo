#!/bin/sh
# builds the development harness (reads shaders from src/ at run time)
cd "$(dirname "$0")" && mkdir -p build && clang -DDEV -O2 -g -Wall -Wno-deprecated-declarations -Wno-unused -o build/dev src/main.m src/synth.c -framework Cocoa -framework Metal -framework MetalFX -framework QuartzCore -framework AudioToolbox -framework ImageIO -lcompression
