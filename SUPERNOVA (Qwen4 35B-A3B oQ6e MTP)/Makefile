# SUPERNOVA — an endless 80s-style demo for macOS (arm64)
# Zero dependencies: Cocoa + Metal + CoreAudio + system zlib.

CC      = clang
.DEFAULT_GOAL := supernova
ARCH    = -arch arm64 -mmacosx-version-min=13.0
CFLAGS  = $(ARCH) -Oz -std=c++17 -fobjc-arc -Wall -Wno-unused-function \
          -fno-stack-protector -fno-exceptions -fno-rtti -Ibuild
LDFLAGS = $(ARCH) -Wl,-S -Wl,-dead_strip -lc++ -lz \
          -framework Foundation -framework AppKit -framework Metal \
          -framework MetalKit -framework QuartzCore -framework CoreAudio \
          -framework AudioToolbox

SRC = src/main.mm src/audio.mm src/shaders.mm

build/pack: tools/pack.c
	@mkdir -p build
	$(CC) $(ARCH) -O2 tools/pack.c -o $@ -lz

build/shaderblob.h: src/shaders.msl build/pack
	@mkdir -p build
	build/pack src/shaders.msl build/shaderblob.h

supernova: $(SRC) src/supernova.h build/shaderblob.h
	$(CC) $(CFLAGS) $(SRC) -o $@ $(LDFLAGS)
	@echo "supernova: $$(stat -f %z supernova) bytes"

devtools: $(SRC) src/supernova.h build/shaderblob.h
	@mkdir -p build
	$(CC) $(CFLAGS) -DSN_DEVTOOLS $(SRC) -o build/supernova-dev $(LDFLAGS)
	@echo "supernova-dev: $$(stat -f %z build/supernova-dev) bytes"

run: supernova
	./supernova

clean:
	rm -rf build supernova

.PHONY: run clean devtools