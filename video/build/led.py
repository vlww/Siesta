import subprocess,numpy as np,sys,colorsys
W,H=480,270
def frames(a,b,fps=10):
    raw=subprocess.run(['ffmpeg','-v','error','-ss',str(a),'-t',str(b-a),'-i','build/proxies/4_camera.mp4','-vf',f'fps={fps},scale={W}:{H}','-f','rawvideo','-pix_fmt','rgb24','-'],capture_output=True).stdout
    return np.frombuffer(raw,np.uint8).reshape(-1,H,W,3).astype(float)
def name(h,s,v):
    if v<0.45 or s<0.35: return '-'
    h*=360
    if h<20 or h>335: return 'red'
    if h<70: return 'yellow'
    if h<170: return 'green'
    if h<260: return 'blue'
    return 'purple'
for a,b in [(7,16),(144,200),(244,262)]:
    F=frames(a,b); prev=None
    for i,f in enumerate(F):
        t=a+i/10
        mx=f.max(2); mn=f.min(2); S=(mx-mn)/np.maximum(mx,1)
        lum=f.mean(2)
        # local darkness: box mean of luminance
        k=9; pad=np.pad(lum,k,mode='edge'); c=np.cumsum(np.cumsum(pad,0),1)
        box=(c[2*k:,2*k:]-c[:-2*k,2*k:]-c[2*k:,:-2*k]+c[:-2*k,:-2*k])/(2*k)**2
        box=box[:H,:W]
        m=(mx>140)&(S>0.4)&(box<95)
        m[:int(H*0.22)]=False; m[:, :int(W*0.4)]=False
        ys,xs=np.nonzero(m)
        if len(ys)==0: lab='-'; pos=None
        else:
            j=np.argmax(mx[ys,xs]*S[ys,xs]); y,x=ys[j],xs[j]
            r,g,bb=f[y,x]/255; h,s,v=colorsys.rgb_to_hsv(r,g,bb); lab=name(h,s,v); pos=(x,y)
        if lab!=prev: print(f"{t:6.1f} {lab:7s} {pos}"); prev=lab
