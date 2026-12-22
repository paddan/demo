# strips and compresses the shader library into a C header
import re,lzma,pathlib
r=pathlib.Path(__file__).resolve().parent.parent
names="common lit main fold city terra poly liquid turb hole attr slime post".split()
blob=b"";off=[]
for n in names:
    s=(r/"src/gpu"/(n+".metal")).read_text()
    s=re.sub(r"//.*","",s);out=[]
    for l in s.split("\n"):
        l=re.sub(r"\s+"," ",l).strip()
        if l: out.append(l)
    off.append(len(blob));blob+=("\n".join(out)+"\n").encode()+b"\0"
z=lzma.compress(blob,format=lzma.FORMAT_XZ,preset=9|lzma.PRESET_EXTREME,check=lzma.CHECK_NONE)
(r/"build/gpu.h").write_text("enum{"+",".join(f"S_{n}={o}" for n,o in zip(names,off))+f",GLEN={len(blob)},GZN={len(z)}}};\nstatic const unsigned char GZ[]={{"+",".join(map(str,z))+"};\n")
print("shaders",len(blob),"->",len(z))
