CC=clang
FLAGS=-std=c11 -Oz -Wall -Wextra -Wno-cast-function-type-strict -ffast-math -mmacosx-version-min=13.0 -fno-unwind-tables
LIBS=-framework Cocoa -framework Metal -framework QuartzCore -framework AudioToolbox -lobjc -lz
.PHONY: all clean check verify
all: check

gpu.h: light.metal
	perl -MCompress::Zlib -0777 -ne 'print "static const unsigned char gpu[] = {", join(",", unpack("C*",compress($$_,9))), "};\n"' $< > $@

AEON: main.c journey.h music.h gpu.h Makefile
	$(CC) $(FLAGS) main.c $(LIBS) -o $@
	strip -x $@
	codesign -fs - $@

check: AEON
	codesign --verify --strict $<
	@wc -c $<
	@test $$(wc -c < $<) -le 100000

proof: main.c journey.h music.h gpu.h Makefile
	$(CC) $(FLAGS) -DPROOF main.c $(LIBS) -o $@

live: main.c journey.h music.h gpu.h Makefile
	$(CC) $(FLAGS) -DSILENT_TEST -DTEST_TIME=135 main.c $(LIBS) -o $@

clean:
	rm -f AEON gpu.h proof live verify

verify: verify.c music.h journey.h
	$(CC) -std=c11 -O2 -Wall -Wextra verify.c -o $@
	./verify
