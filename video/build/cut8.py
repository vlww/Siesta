import subprocess,numpy as np
sr=48000
x=np.frombuffer(subprocess.run(['ffmpeg','-v','error','-i','build/audio/8.wav','-f','f32le','-ac','1','-ar',str(sr),'-'],capture_output=True).stdout,np.float32).copy()
def env(t0,t1):
    a,b=int(t0*sr),int(t1*sr); w=int(0.01*sr)
    r=[np.sqrt(np.mean(x[i:i+w]**2)) for i in range(a,b,int(0.005*sr))]
    return np.array(r)
def quiet(t,span=0.08):
    r=env(t-span,t+span); i=int(np.argmin(r)); return t-span+i*0.005, 20*np.log10(r[i]+1e-9)
a,da=quiet(19.08); b,db=quiet(19.94)
print('cut',round(a,3),round(da,1),'dB ->',round(b,3),round(db,1),'dB')
f=int(0.01*sr); ia,ib=int(a*sr),int(b*sr)
ramp=np.linspace(0,1,f,dtype=np.float32)
mid=x[ia:ia+f]*(1-ramp)+x[ib:ib+f]*ramp
y=np.concatenate([x[:ia],mid,x[ib+f:]])
subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(sr),'-ac','1','-i','-','build/audio/8_cut.wav'],input=y.tobytes())
print('removed',round((len(x)-len(y))/sr,3),'s')
