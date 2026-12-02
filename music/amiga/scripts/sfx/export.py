# The Amiga game's sound effects as 15,625 Hz u8 samples (what scripts/sfx_pack.py packs), rendered with render.py's
# model of bm.2's sound driver over the samples in sound1.bin-sound3.bin.
#   export.py [OUTDIR]      writes OUTDIR/fxNN_<event>[_vK].wav (default out/sfx) and export.json, from the files in
#                           music/amiga/out/files (d1_bm.2.unpacked, d1_sound1.bin ...)
# render_all() is the same from the files' bytes (scripts/amiga.py: from the disk image, for the release and patcher).
import sys, os, json, math
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import amsfx
from render import *
NAMES=json.load(open(Path(__file__).resolve().parent/'names.json'))
LOOPS={19:1,52:1,60:1,66:1}
SLIDE={23:150,58:150}
def render_all(bm2,s1,s2,s3):
  """bm.2 unpacked, sound1-3.bin -> ({file name: uint8 samples at 15625 Hz}, rows for export.json)."""
  def mem(kind):
    m=bytearray(bm2); o=0x31fde-0x84; m[o:o+len(s1)]=s1   # level start loads sound1.bin to $31FDE
    if kind=='w13': o=0x35dac-0x84; m[o:o+len(s3)]=s3      # guardian stage, worlds 1/3: sound3.bin -> $35DAC
    if kind=='w24': o=0x3822e-0x84; m[o:o+len(s2)]=s2      # guardian stage, worlds 2/4: sound2.bin -> $3822E
    return bytes(m)
  amsfx.d=bytes(bm2)
  out={}; rows=[]
  for n in range(67):
    nm=NAMES.get(str(n))
    if not nm: continue
    e=amsfx.fx(n); cnt=(e[0]&0x7f)+1; mode=e[5]
    basev=list(e[1:1+cnt])
    if mode in (1,3,5): variants=[[s+i for s in basev] for i in range({1:2,3:4,5:5}[mode])]
    elif mode==6: variants=[[s+i for s in basev] for i in (1,2,3)]
    elif mode&0x80: variants=[[e[1+i]] for i in range((mode&0x7f)+1)]
    elif mode==9: variants=[list(amsfx.fx(n+1)[1:3])]
    else: variants=[basev]
    kinds={44:['lvl','w13'],61:['w13'],63:['w13'],64:['w24'],65:['w24']}.get(n,['lvl'])
    for kind in kinds:
      amsfx.d=mem(kind)
      for vi,v in enumerate(variants):
        mix,chs,t=render_fx(v,maxticks=SLIDE.get(n,3000),loops=LOOPS.get(n))
        if n in LOOPS: mix=(mix+[0.0]*(t*1250))[:(t-1)*1250]
        fn=nm+({'w13':'_w1w3','w24':'_w2w4'}.get(kind,'') if n==44 and kind!='lvl' else '')+('_v%d'%(vi+1) if len(variants)>1 else '')+'.wav'
        out[fn],peak=to_u8(mix)
        insl=sorted({ev[4] for c in chs for ev in c.events if ev[3]>0})
        rows.append(dict(fx=n,file=fn,secs=round(len(mix)/FS,3),ticks=t,peak_db=round(20*math.log10(max(peak,1e-6)/127),1),
          scripts=['$%02X'%x for x in v],ins=insl,loop=n in LOOPS or n in SLIDE,
          pers=sorted({ev[2] for c in chs for ev in c.events if ev[3]>0})[:6]))
  amsfx.d=mem('lvl')
  return out,rows
if __name__=='__main__':
  ROOT=Path(__file__).resolve().parents[4]                                    # the repository
  OUT=sys.argv[1] if len(sys.argv)>1 else str(ROOT/'out'/'sfx')
  F=ROOT/'music'/'amiga'/'out'/'files'
  rd=lambda n: (F/n).read_bytes()
  wavs,rows=render_all(rd('d1_bm.2.unpacked'),rd('d1_sound1.bin'),rd('d1_sound2.bin'),rd('d1_sound3.bin'))
  os.makedirs(OUT,exist_ok=True)
  for fn,u8 in wavs.items():
    with wave.open(OUT+'/'+fn,'wb') as w:
      w.setnchannels(1); w.setsampwidth(1); w.setframerate(15625); w.writeframes(u8.tobytes())
  # raw instruments
  inst=[]
  for i in range(53):
    I=amsfx.ins(i); a=I['addr']; ln=I['lenw']*2
    inst.append(dict(n=i,addr='$%05X'%a,len=ln,loop=bool(I['flag']&0x8000),rep=I['rep'],tab=I['tab']))
  json.dump(dict(fx=rows,ins=inst),open('export.json','w'),indent=1)
  for r in rows: print(r['fx'],r['file'],r['secs'],r['peak_db'],r['scripts'],r['ins'],r['pers'])
