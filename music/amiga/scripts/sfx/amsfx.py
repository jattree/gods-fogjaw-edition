# Render the Amiga game's sound effects: export.py writes out/sfx/*.wav (what sfx_pack.py packs).
# Needs bm.2 unpacked (load base $84) and sound1.bin-sound3.bin from the Amiga disk 1: export.py reads them from
# music/amiga/out/files/ (d1_bm.2.unpacked, d1_sound1.bin ...), scripts/amiga.py from the disk image.
# render.py re-implements the bm.2 sound driver ($1FAF6/$1FCB8).
# Amiga Gods sfx tables (bm.2 unpacked, load base $84)
from pathlib import Path
AM=Path(__file__).resolve().parents[2]/'out'/'files'/'d1_bm.2.unpacked'
d=AM.read_bytes() if AM.exists() else b''; B=0x84        # (export.render_all sets d from the disk instead)
def rb(a): return d[a-B]
def rw(a): return int.from_bytes(d[a-B:a-B+2],'big')
def rl(a): return int.from_bytes(d[a-B:a-B+4],'big')
FX=0x20bce; SCR=0x21c3a; INS=0x3a38a; PER=0x2080e; PRE=0x20d60; ENV=0x20f5e
def fx(n): return d[FX+6*n-B:FX+6*n+6-B]
def script(n): return rl(SCR+4*n)
def ins(i):
  a=INS+14*i; return dict(flag=rw(a),rep=rw(a+2),lenw=rw(a+4),addr=rl(a+6),tab=rl(a+10))
OPS={0x80:('vol',1),0x84:('skip',1),0x88:('restart',0),0x8c:('dur',1),0x90:('wait',0),0x94:('tempo',1),0x98:('dursum',-1),
 0x9c:('preset',1),0xa0:('nop',1),0xa4:('nop',1),0xa8:('flags',1),0xac:('end',0),0xb0:('call',1),0xb4:('ret',0),
 0xb8:('transp+',1),0xbc:('transp',1),0xc0:('loop',1),0xc4:('endloop',0),0xc8:('env',1),0xcc:('noenv',0),0xd0:('ins',1),0xd4:('jump',1)}
def dis(n,maxlen=80):
  a=script(n); out=[]
  for _ in range(maxlen):
    c=rb(a); a+=1
    if c<0x80: out.append('n%02x'%c); continue
    nm,k=OPS.get(c,('?%02x'%c,0))
    if k==-1:
      m=rb(a); args=[rb(a+1+i) for i in range(m)]; a+=1+m; out.append('%s%s'%(nm,args)); continue
    args=[rb(a+i) for i in range(k)]; a+=k
    out.append(nm+(' %02x'%args[0] if args else ''))
    if nm in ('end','restart','jump','ret'): break
  return ' '.join(out)
if __name__=='__main__':
  for n in range(67):
    e=fx(n); print('FX %2d [%s]'%(n,e.hex(' ')))
    cnt=(e[0]&0x7f)+1
    seen=set()
    for s in list(e[1:1+cnt])+([e[1]+k for k in range(1,5)] if e[5] in (1,3,5,6) else [])+(list(e[1:5]) if e[5]&0x80 else []):
      if s and s not in seen: seen.add(s); print('   s%02x: %s'%(s,dis(s)))
