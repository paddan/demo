# CHRYSALIS - native arm64 macOS demo. C + Metal + AudioQueue, no assets.
CC      = clang
WARN    = -Wall -Wextra -Wno-deprecated-declarations -Wno-cast-function-type-strict -Wno-unused-function
COMMON  = -std=c11 -ffast-math -fno-stack-protector -mmacosx-version-min=13.0 -fno-unwind-tables -fno-asynchronous-unwind-tables -Ibuild
RELFLAGS= $(COMMON) -Oz $(WARN)
DEVFLAGS= $(COMMON) -O2 -DDEV $(WARN)
LIBS    = -framework Cocoa -framework Metal -framework QuartzCore -framework AudioToolbox -framework CoreGraphics -framework CoreText -framework ImageIO -framework CoreFoundation -lobjc -lz
NAME    = CHRYSALIS

.PHONY: all dev clean size check run
all: $(NAME)

build/gpu.h: src/gpu.metal
	@mkdir -p build
	perl -MCompress::Zlib -0777 -ne 's{//[^\n]*}{}g; s/^[ \t]+//mg; s/[ \t]+$$//mg; s/\n+/\n/g; my $$c=compress($$_,9); print "static const unsigned char gpu_z[] = {", join(",", unpack("C*",$$c)), "};\nstatic const unsigned long GPU_ZLEN = sizeof(gpu_z);\n"' $< > $@

$(NAME): src/host.c src/synth.h src/show.h src/score.h build/gpu.h Makefile
	$(CC) $(RELFLAGS) src/host.c $(LIBS) -Wl,-dead_strip -o $@
	strip -x $@
	codesign -fs - $@ 2>/dev/null
	@printf "release: %s bytes\n" "$$(wc -c < $@ | tr -d ' ')"
	@test $$(wc -c < $@) -le 100000

build/chrysalis-dev: src/host.c src/synth.h src/show.h src/score.h build/gpu.h Makefile
	@mkdir -p build
	$(CC) $(DEVFLAGS) src/host.c $(LIBS) -o $@

dev: build/chrysalis-dev

run: $(NAME)
	./$(NAME)

check: $(NAME)
	codesign --verify --strict $(NAME)
	@test $$(wc -c < $(NAME)) -le 100000
	@echo "codesign + size limit OK: $$(wc -c < $(NAME)) bytes"

clean:
	rm -rf build/gpu.h build/chrysalis-dev build/wavtest build/test.wav build/*.png build/*.wav $(NAME)
