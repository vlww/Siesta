# ECTemp (Buller et al. 2013, Physiol Meas 34:781): Kalman filter estimating core temp from HR, 1-min steps
import numpy as np, pandas as pd
def ectemp(hr_by_min, ct0=37.1, v0=0.0, gamma=0.022**2, sigma=18.88):
    b2,b1,b0=-4.5714,384.4286,-7887.1
    ct,v=ct0,v0; out=[]
    for hr in hr_by_min:
        v=v+gamma                      # time update (a=1)
        if hr==hr:                     # observation available
            c=b2*ct**2+b1*ct+b0; dc=2*b2*ct+b1
            K=v*dc/(dc**2*v+sigma**2); ct=ct+K*(hr-c); v=(1-K*dc)*v
        out.append((ct,np.sqrt(v)))
    return out
def psi(ct,hr,ct0,hr0): return 5*(ct-ct0)/(39.5-ct0)+5*(hr-hr0)/(180-hr0)
if __name__=="__main__":
    mins=pd.date_range("2026-11-30 23:17","2026-11-30 23:59",freq="1min")
    obs={"23:20":104,"23:25":132,"23:30":129,"23:40":137,"23:45":142,"23:50":138,"23:55":108}  # burst HRs; 23:35 dropped (cadence artifact)
    hr=[obs.get(m.strftime('%H:%M'),np.nan) for m in mins]
    hrfill=pd.Series(hr).interpolate(limit_direction='both').values
    res=ectemp(hr); HR0=62
    for m,(ct,sd),h,hf in zip(mins,res,hr,hrfill):
        if m.minute%5==0 or m.strftime('%H:%M') in ('23:17','23:51','23:57'):
            print(m.strftime('%H:%M'),f"HR {'%3d'%h if h==h else '  -'}  core est {ct:.2f} ±{sd:.2f} °C   PSI {psi(ct,hf,37.1,HR0):.1f}")
    # steady-state core temp implied by sustained HR 140
    r=np.roots([-4.5714,384.4286,-7887.1-140]); print("steady-state core at HR 140:",np.round(r[(r>36)&(r<41)],2))
