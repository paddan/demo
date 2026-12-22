#!/bin/sh
# builds ./hapax, one self-contained executable below 100 000 bytes
set -e
cd "$(dirname "$0")"
python3 pack.py
clang -Oz -flto -fno-objc-arc -fno-stack-protector -fno-asynchronous-unwind-tables -fno-unwind-tables -fvisibility=hidden -ffast-math -mmacosx-version-min=14.0 -Wno-deprecated-declarations \
  -o hapax src/main.m src/synth.c -framework Cocoa -framework Metal -framework MetalFX -framework QuartzCore -framework AudioToolbox -lcompression -Wl,-dead_strip,-dead_strip_dylibs,-x,-no_data_const,-objc_stubs_small,-no_function_starts,-no_data_in_code_info
strip hapax 2>/dev/null; codesign -f -s - hapax 2>/dev/null
S=$(stat -f %z hapax); echo "hapax: $S bytes"; [ "$S" -le 100000 ] || { echo "TOO BIG"; exit 1; }
