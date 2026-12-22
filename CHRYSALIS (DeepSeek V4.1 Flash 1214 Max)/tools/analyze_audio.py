import sys, wave, math, array
path = sys.argv[1] if len(sys.argv)>1 else 'build/test.wav'
w=wave.open(path,'rb'); sr=w.getframerate(); n=w.getnframes(); ch=w.getnchannels()
raw=w.readframes(n); a=array.array('h'); a.frombytes(raw)
BPM=112.0; beat_sec=60.0/BPM
secs=[('BOOT',0,8),('RASTER',16,48),('VECTOR',48,80),('AWAKEN',80,120),('BLOOM',120,168),('SKYWAY',168,200),('APOTHEOSIS',200,232),('REBOOT',232,260),('TAIL',258,264)]
print(f"file {path}: {n/sr:.2f}s, {ch}ch, {sr}Hz")
def stats(bl,br,lo,hi):
    if hi<=lo: return (0,0,0,0)
    sL=sum(x*x for x in bl[lo:hi]); sR=sum(x*x for x in br[lo:hi]); sM=sum((bl[i]+br[i])**2 for i in range(lo,hi)); sS=sum((bl[i]-br[i])**2 for i in range(lo,hi))
    pk=max(max(abs(x) for x in bl[lo:hi]), max(abs(x) for x in br[lo:hi]))/32768.0
    rmsL=math.sqrt(sL/(hi-lo))/32768.0; rmsR=math.sqrt(sR/(hi-lo))/32768.0; rmsM=math.sqrt(sM/(2*(hi-lo)))/32768.0; rmsS=math.sqrt(sS/(2*(hi-lo)))/32768.0
    db=lambda x: 20*math.log10(x+1e-12)
    return db((rmsL+rmsR)/2), db(pk), db(rmsS/(rmsM+1e-12)), rmsL/(rmsR+1e-12)
bl=a[0::2]; br=a[1::2]
for name,b0,b1 in secs:
    lo=int(b0*beat_sec*sr); hi=min(n,int(b1*beat_sec*sr))
    rms,peak,sm,lr=stats(bl,br,lo,hi)
    print(f"{name:11s} {b0:3d}-{b1:3d} beats  RMS {rms:6.1f} dBFS  peak {peak:6.1f}  side/mid {sm:6.1f} dB  L/R {lr:4.2f}")
# clipping and silence
clip=sum(1 for x in a if x>=32767 or x<=-32767)
print('clipped samples:',clip, 'max sample:', max(max(abs(x) for x in bl),max(abs(x) for x in br)))
tailpk=max(max(abs(x) for x in bl[int(258.5*beat_sec*sr):]), max(abs(x) for x in br[int(258.5*beat_sec*sr):]))
print('tail peak after beat 258.5:', tailpk)
# per bar RMS table
print('per-bar RMS dB:')
for bar in range(64):
    lo=int(bar*4*beat_sec*sr); hi=min(n,int((bar+1)*4*beat_sec*sr)); rms,peak,sm,lr=stats(bl,br,lo,hi)
    print(f"{bar:2d}:{rms:5.1f}/{peak:4.1f}", end='  ' if (bar%8)!=7 else '\n')
