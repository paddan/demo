CXX = xcrun clang++
FLAGS = -std=c++20 -O3 -ffast-math -fno-exceptions -fno-rtti -fno-math-errno -fno-objc-arc -mmacosx-version-min=14.0 -arch arm64 -Wall -Wextra -Wno-unused-parameter
LIB = -framework AppKit -framework Metal -framework QuartzCore -framework AudioToolbox -framework CoreAudio -lz -Wl,-dead_strip,-x
SRC = ion.mm director.h score.h frame.h synth.h build/shader.h

all: IONLACE
build/shader.h: frame.h light.metal pack.py
	mkdir -p build
	/usr/bin/python3 pack.py

IONLACE: $(SRC) Makefile
	$(CXX) $(FLAGS) ion.mm $(LIB) -o $@
	strip -x $@
	codesign -fs - $@
	wc -c $@
	test $$(stat -f %z $@) -le 100000

build/checks: $(SRC) checks.h Makefile
	$(CXX) $(FLAGS) -DCHECKS ion.mm $(LIB) -o $@

check: IONLACE build/checks
	codesign --verify --strict IONLACE
	test $$(stat -f %z IONLACE) -le 100000
	./build/checks

check-display: build/checks
	./build/checks --display

.PHONY: all check check-display
