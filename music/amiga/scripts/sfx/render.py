import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
# Render Amiga Gods sound effects (bm.2 sfx driver $1FAF6/$1FCB8 re-implemented) to WAV.
import sys, struct, wave, os
import numpy as np
from amsfx import *
PAL=3546895; FS=62500; TICK=50
def s8(b): return b-256 if b>127 else b
def sx(b): return b-256 if b>127 else b
class Ch:
  def __init__(s,scr,glob):
    s.ptr=script(scr); s.stack=[]; s.cd=0; s.dur=0; s.vol=0; s.tr=0; s.ins=ins(0); s.tab=s.ins['tab']
    s.flags=0; s.pre=[0]*15; s.vc=[0,0]; s.vs=[0,0]; s.pc=[0,0,0]; s.ps=[0,0,0]; s.vofs=0; s.pofs=0
    s.per70=428; s.per=428; s.v44=0; s.retrig=False; s.g=glob
    s.play=None; s.pos=0.0; s.loop=None; s.events=[]; s.restarts=0
  def reload_v(s):
    for i in range(2): s.vc[i]=s.pre[10+i]; s.vs[i]=s.pre[0+i]
  def reload_p(s):
    for i in range(3): s.pc[i]=s.pre[12+i]; s.ps[i]=s.pre[2+i]
  def tick(s,t):
    if s.ptr is None: return
    if s.cd: s.cd-=1
    else:
      if s.ins['rep']==0: s.play=None
      while True:
        c=rb(s.ptr); s.ptr+=1
        if c<0x80:
          idx=(c*4+s.tr)*2
          s.per70=rw(s.tab+idx); s.retrig=True; s.reload_v(); s.vofs=0; s.reload_p(); s.pofs=0
          s.events.append((t,c,s.per70,s.vol,s.insno)); break
        if c==0x80: s.vol=rb(s.ptr); s.ptr+=1
        elif c in (0x84,0xa0,0xa4): s.ptr+=1
        elif c==0x88: s.ptr=s.start; s.restarts+=1
        elif c==0x8c: s.dur=rb(s.ptr)*s.g['tempo']; s.ptr+=1
        elif c==0x90: break
        elif c==0x94: s.g['tempo']=750//rb(s.ptr); s.ptr+=1
        elif c==0x98:
          m=rb(s.ptr); s.dur=sum(rb(s.ptr+1+i) for i in range(m))*s.g['tempo']; s.ptr+=1+m
        elif c==0x9c:
          s.flags&=~3; p=rb(s.ptr); s.ptr+=1
          s.pre=[sx(rb(PRE+15*p+i)) for i in range(15)]
          s.vc=[0,0]; s.pc=[0,0,0]; s.vofs=0; s.pofs=0
        elif c==0xa8: s.flags|=rb(s.ptr); s.ptr+=1
        elif c==0xac: s.ptr=None; s.play=None; return
        elif c==0xb0: s.stack.append(s.ptr+1); s.ptr=script(rb(s.ptr))
        elif c==0xb4: s.ptr=s.stack.pop()
        elif c==0xb8:
          v=sx(rb(s.ptr)); s.ptr+=1; s.tr = s.tr+v if v else 0
        elif c==0xbc: s.tr=sx(rb(s.ptr)); s.ptr+=1
        elif c==0xd0:
          s.insno=rb(s.ptr); s.ins=ins(s.insno); s.ptr+=1
          t2=s.ins['tab']; s.tab=0x2080e if (t2>>0)==0 else t2
          # instrument long selects table: 0 -> $2080E, 1 -> $2086E, else $208CE (code $202DE)
          v=t2&0xff if t2<256 else None
          s.tab = 0x2080e if t2==0 else 0x2086e if t2==1 else 0x208ce
        elif c==0xd4: s.ptr=script(rb(s.ptr))
        else: raise Exception('op %x'%c)
      s.cd=s.dur
      s.cd-=1
    # volume slide (no envelope in any sfx script)
    act=False
    for i in range(2):
      if s.vc[i]: s.vc[i]-=1; act=True; break
      if s.vs[i]: s.vs[i]-=1; s.vofs+=s.pre[5+i]; s.vc[i]=s.pre[10+i]; act=True; break
    if not act:
      s.vofs=0
      if s.flags&1: s.reload_v()
    act=False
    for i in range(3):
      if s.pc[i]: s.pc[i]-=1; act=True; break
      if s.ps[i]: s.ps[i]-=1; s.pofs+=s.pre[7+i]; s.pc[i]=s.pre[12+i]; act=True; break
    if not act and (s.flags&2): s.reload_p()
    s.v44=(s.vol+s.vofs)&63
    s.per=(s.per70+s.pofs)&0xffff
  def hw(s):
    if s.retrig:
      s.retrig=False; i=s.ins
      s.play=(i['addr'],i['lenw']*2); s.pos=0.0
      s.loop=(i['addr']+i['rep'],(i['lenw']-i['rep']//2)*2) if i['flag']&0x8000 else None
  def render(s,n):
    out=[0.0]*n
    if s.play is None or s.per<=0: return out
    step=PAL/s.per/FS
    for k in range(n):
      a,l=s.play
      if s.pos>=l:
        if s.loop and s.loop[1]>0: s.play=s.loop; s.pos-=l; a,l=s.play
        else: s.play=None; break
      out[k]=s8(rb(a+int(s.pos)))*s.v44/64.0
      s.pos+=step
    return out
def render_fx(scripts,maxticks=600,loops=None):
  g={'tempo':2}
  chs=[]
  for s in scripts:
    c=Ch(s,g); c.start=c.ptr; c.insno=0; chs.append(c)
  spt=FS//TICK; mix=[]
  for t in range(maxticks):
    for c in chs: c.tick(t)
    if loops is not None and chs[0].restarts>=loops: break
    for c in chs: c.hw()
    bufs=[c.render(spt) for c in chs]
    mix.extend(sum(b[k] for b in bufs) for k in range(spt))
    if all(c.ptr is None for c in chs): break
  # trim trailing silence
  while mix and abs(mix[-1])<0.5: mix.pop()
  return mix,chs,t+1
TAPS=255
def lowpass(n=TAPS,cut=0.97*7812.5/62500):
  """The decimation filter, 62.5 kHz -> 15,625 Hz: a Kaiser-windowed sinc (beta 9) cut off at 97% of the new Nyquist
  frequency, unity gain (as ffmpeg's resampler, which made these before)."""
  k=np.arange(n)-(n-1)/2
  h=2*cut*np.sinc(2*cut*k)*np.kaiser(n,9)
  return h/h.sum()
def to_15625(mix):
  """Float samples at FS (62.5 kHz) -> float samples at 15,625 Hz (every 4th of the low-passed signal)."""
  x=np.asarray(mix,np.float64)
  return np.convolve(x,lowpass())[TAPS//2:TAPS//2+len(x)][::4]
def to_u8(mix,norm=True):
  """-> (uint8 samples at 15,625 Hz, peak): normalised to a peak of 127 unless norm is False."""
  peak=max(float(np.max(np.abs(np.asarray(mix,np.float64)))) if len(mix) else 0.0,1e-9)
  y=to_15625(mix)*((127.0/peak) if norm else 1.0)
  return np.clip(np.round(y)+128,0,255).astype(np.uint8),peak
def write_wav(path,mix,norm=True):
  u8,peak=to_u8(mix,norm)
  with wave.open(path,'wb') as w:
    w.setnchannels(1); w.setsampwidth(1); w.setframerate(15625); w.writeframes(u8.tobytes())
  return peak
