"""Embed the complete Metal source in the program's read-only data segment."""
from pathlib import Path
import zlib

source = b"\n".join(Path(p).read_bytes() for p in ("frame.h", "light.metal"))
packed = zlib.compress(source, 9)
initializer = ",".join(map(str, packed))
Path("build/shader.h").write_text(
    f"static const int lengthMSL={len(source)};\n"
    'static const unsigned char codeMSL[] __attribute__((section("__DATA_CONST,__shader")))='
    f"{{{initializer}}};\n",
    encoding="ascii",
)
