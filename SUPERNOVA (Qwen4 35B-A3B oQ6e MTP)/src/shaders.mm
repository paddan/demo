// SUPERNOVA — shader library loader.
//
// The MSL source lives in src/shaders.msl (prelude + 13 fragment entries).
// tools/pack.c compresses it with zlib into build/shaderblob.h, which is
// compiled into the binary; at startup we inflate it once and hand the
// source to Metal. Keeps the executable small.

#import <Foundation/Foundation.h>
#include "supernova.h"
#include <zlib.h>
#include "shaderblob.h"

NSString *SNShaderLibrarySource(void) {
    uLongf destLen = kShaderRawLen + 1;
    Bytef *buf = (Bytef *)malloc(destLen);
    if (!buf) return nil;
    if (uncompress(buf, &destLen, kShaderZ, kShaderZLen) != Z_OK) {
        fprintf(stderr, "shader blob decompress failed\n");
        exit(1);
    }
    buf[destLen] = 0;
    NSString *s = [NSString stringWithUTF8String:(const char *)buf];
    free(buf);
    return s;
}