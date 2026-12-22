#!/usr/bin/env python3
"""Minify the shader library and the world grammar, squeeze them with LZMA and emit src/blob.h."""
import re,subprocess,sys,os,tempfile
d=os.path.join(os.path.dirname(os.path.abspath(__file__)),'src')
def mini(s):
    s=re.sub(r'//[^\n]*','',s);out=[]
    for l in s.split('\n'):
        l=l.strip()
        if not l:continue
        if l.startswith('#'):out.append('\n'+l+'\n');continue
        l=re.sub(r'\s+',' ',l);l=re.sub(r' ?([-+*/=<>?:;,(){}\[\]|&!]) ?',r'\1',l);out.append(l+' ' if l[-1].isalnum() else l)
    return re.sub(r'\n+','\n',''.join(out)).strip('\n')+'\n'
rd=lambda n:open(os.path.join(d,n)).read()
g='\n'.join(l for l in rd('worlds.txt').split('\n') if l and not l.startswith('//'))+'\n'
raw=(mini(rd('prelude.metal'))+'\1'+g+'\1'+mini(rd('fixed.metal'))).encode()
with tempfile.TemporaryDirectory() as t:
    a,b=t+'/a',t+'/b';open(a,'wb').write(raw)
    subprocess.check_call(['compression_tool','-encode','-a','lzma','-i',a,'-o',b]);z=open(b,'rb').read()
open(os.path.join(d,'blob.h'),'w').write('#define RAWLEN %d\nstatic const unsigned char blob[]={%s};\n'%(len(raw),','.join(map(str,z))))
print('text %d -> %d bytes'%(len(raw),len(z)))
