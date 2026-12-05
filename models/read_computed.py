import pandas as pd, glob, os, io
def split_brackets(line):
    out=[];cur='';depth=0
    for ch in line.rstrip('\n'):
        if ch=='[':depth+=1
        if ch==']':depth-=1
        if ch==',' and depth==0: out.append(cur);cur=''
        else: cur+=ch
    out.append(cur);return out
def read_sleep(f):
    L=open(f).read().splitlines(); hdr=L[0].split(','); rows=[split_brackets(l) for l in L[1:] if l.strip()]
    return pd.DataFrame([r[:len(hdr)] for r in rows],columns=hdr[:len(rows[0])] if rows else hdr)
def cat(p,t):
    fs=sorted(glob.glob(f"{p}/{t}/*.csv"))
    if not fs: return pd.DataFrame()
    rd=read_sleep if t=='sleep' else (lambda f: pd.read_csv(f,dtype=str))
    return pd.concat([rd(f) for f in fs],ignore_index=True)
num=lambda x: pd.to_numeric(x,errors='coerce')
