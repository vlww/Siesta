import pandas as pd, numpy as np
from scipy.signal import butter, filtfilt, periodogram
tz='America/Chicago'
def load(d,f):
    x=pd.read_csv(f"{d}/{f}.csv"); x.index=pd.DatetimeIndex(pd.to_datetime(x.iloc[:,0],unit='ns',utc=True)).tz_convert(tz); return x.iloc[:,1:]
BPM=np.arange(50,201)
def spectra(d,a,b,win=10,step=2):
    a=pd.Timestamp(a,tz=tz);b=pd.Timestamp(b,tz=tz)
    p=load(d,'ppg');p=p[(p.index>=a)&(p.index<b)]
    m=load(d,'imu');m=m[(m.index>=a)&(m.index<b)];mag=np.sqrt((m**2).sum(axis=1))
    fs=50;B,A=butter(3,[0.8,3.4],btype='band',fs=fs)
    T=[];S=[];ACC=[]
    for s in pd.date_range(p.index[0],p.index[-1]-pd.Timedelta(seconds=win),freq=f'{step}s'):
        seg=p[s:s+pd.Timedelta(seconds=win)]
        if len(seg)<win*fs*0.9: continue
        tot=np.zeros(len(BPM))
        for ch in ['ppg_green','ppg_ir']:
            v=seg[ch].interpolate().bfill().values
            x=filtfilt(B,A,v-v.mean()); f,P=periodogram(x*np.hanning(len(x)),fs=fs,nfft=8192)
            Pi=np.interp(BPM/60,f,P); tot+=Pi/Pi.max()
        am=mag[s:s+pd.Timedelta(seconds=win)].values
        y=filtfilt(B,A,am-am.mean()); fa,Pa=periodogram(y*np.hanning(len(y)),fs=fs,nfft=8192)
        Pa=np.interp(BPM/60,fa,Pa); Pa/=Pa.max()
        cad=BPM[np.argmax(Pa)]
        # suppress where accel spectrum is strong (motion artifact), plus sub/super-harmonics of cadence
        w=1-0.9*Pa
        for k in (0.5,1,2):
            w[np.abs(BPM-cad*k)<3]*=0.1
        T.append(s+pd.Timedelta(seconds=win/2));S.append(tot*np.clip(w,0.02,1));ACC.append(cad)
    return T,np.array(S),ACC
def viterbi(S,sd=2.5):
    n,K=S.shape; L=np.log(S/S.sum(1,keepdims=True)+1e-9)
    d=BPM[:,None]-BPM[None,:]; Tr=-(d**2)/(2*sd**2)
    score=L[0].copy(); back=np.zeros((n,K),int)
    for i in range(1,n):
        M=score[None,:]+Tr; back[i]=M.argmax(1); score=M.max(1)+L[i]
    path=[score.argmax()]
    for i in range(n-1,0,-1): path.append(back[i][path[-1]])
    return BPM[np.array(path[::-1])], L
def hr_minutes(d,a,b):
    T,S,ACC=spectra(d,a,b); hr,L=viterbi(S)
    conf=np.array([np.exp(L[i][BPM==h][0])/np.exp(L[i]).max() for i,h in enumerate(hr)])
    r=pd.DataFrame({'hr':hr,'conf':conf,'cad':ACC},index=pd.DatetimeIndex(T))
    return r
