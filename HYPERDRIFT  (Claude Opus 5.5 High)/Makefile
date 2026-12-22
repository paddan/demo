CC      = clang
ARCH    = -arch arm64 -mmacosx-version-min=13.0
CFLAGS  = $(ARCH) -Oz -Wall -Wno-unused-function -fno-stack-protector \
          -fno-unwind-tables -fno-asynchronous-unwind-tables -fomit-frame-pointer
LDFLAGS = $(ARCH) -Wl,-dead_strip -Wl,-S -Wl,-x -Wl,-no_data_const -Wl,-no_function_starts \
          -framework AppKit -framework QuartzCore -framework Metal \
          -framework AudioToolbox -framework CoreText -framework CoreGraphics \
          -framework ImageIO -framework CoreFoundation -lcompression

hyperdrift: src/demo.c build/shader.h
	$(CC) $(CFLAGS) -Ibuild src/demo.c -o $@ $(LDFLAGS)
	@echo "hyperdrift: $$(stat -f %z $@) bytes"

dev: src/demo.c build/shader.h
	$(CC) $(CFLAGS) -DDEV -Ibuild src/demo.c -o build/hyperdrift-dev $(LDFLAGS)

build/shader.h: src/shaders.metal build/pack
	build/pack src/shaders.metal $@

build/pack: tools/pack.c
	@mkdir -p build
	$(CC) -O2 tools/pack.c -o $@ -lcompression

clean:
	rm -rf build hyperdrift

.PHONY: clean dev
